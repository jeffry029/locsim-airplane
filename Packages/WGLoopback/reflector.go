// Package main is the WireGuard side of LocSim's loopback for builds without the Network Extension
// entitlement. The WireGuard app owns the tunnel on this iPhone; this peer, running inside LocSim,
// sends the packets back with source and destination swapped, as LocSimTunnel does.
package main

import (
	"fmt"
	"net"
	"net/netip"
	"os"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"

	"golang.zx2c4.com/wireguard/conn"
	"golang.zx2c4.com/wireguard/device"
	"golang.zx2c4.com/wireguard/tun"
)

// The same addresses as TunnelAddress in LocSimCore.
var (
	deviceAddr = [4]byte{10, 7, 0, 0}
	peerAddr   = [4]byte{10, 7, 0, 1}
)

const (
	mtu = 1280
	tcp = 6
)

// reflect swaps the addresses of a device-to-peer IPv4 TCP packet in place; the checksums stay
// valid. False for anything else, which is dropped.
func reflect(p []byte) bool {
	if len(p) < 20 || p[0]>>4 != 4 || p[9] != tcp ||
		[4]byte(p[12:16]) != deviceAddr || [4]byte(p[16:20]) != peerAddr {
		return false
	}
	copy(p[12:16], peerAddr[:])
	copy(p[16:20], deviceAddr[:])
	return true
}

// reflectorTUN stands in for a network interface: what WireGuard writes comes back on Read.
type reflectorTUN struct {
	packets chan []byte
	events  chan tun.Event
	done    chan struct{}
	once    sync.Once
	count   atomic.Uint64
}

func newReflectorTUN() *reflectorTUN {
	t := &reflectorTUN{packets: make(chan []byte, 1024), events: make(chan tun.Event, 1), done: make(chan struct{})}
	t.events <- tun.EventUp
	return t
}

func (t *reflectorTUN) File() *os.File           { return nil }
func (t *reflectorTUN) MTU() (int, error)        { return mtu, nil }
func (t *reflectorTUN) Name() (string, error)    { return "locsim", nil }
func (t *reflectorTUN) Events() <-chan tun.Event { return t.events }
func (t *reflectorTUN) BatchSize() int           { return 1 }

func (t *reflectorTUN) Close() error {
	t.once.Do(func() { close(t.done); close(t.events) })
	return nil
}

func (t *reflectorTUN) Read(bufs [][]byte, sizes []int, offset int) (int, error) {
	select {
	case p := <-t.packets:
		sizes[0] = copy(bufs[0][offset:], p)
		return 1, nil
	case <-t.done:
		return 0, os.ErrClosed
	}
}

func (t *reflectorTUN) Write(bufs [][]byte, offset int) (int, error) {
	for _, b := range bufs {
		p := append([]byte(nil), b[offset:]...)
		if !reflect(p) {
			continue
		}
		select {
		case t.packets <- p:
			t.count.Add(1)
		case <-t.done:
			return 0, os.ErrClosed
		}
	}
	return len(bufs), nil
}

// loopbackBind keeps the WireGuard socket on 127.0.0.1, so nothing on the Wi-Fi can reach it.
type loopbackBind struct {
	mu   sync.Mutex
	sock *net.UDPConn
}

type endpoint netip.AddrPort

func (e endpoint) ClearSrc()           {}
func (e endpoint) SrcToString() string { return "" }
func (e endpoint) DstToString() string { return netip.AddrPort(e).String() }
func (e endpoint) DstToBytes() []byte  { b, _ := netip.AddrPort(e).MarshalBinary(); return b }
func (e endpoint) DstIP() netip.Addr   { return netip.AddrPort(e).Addr() }
func (e endpoint) SrcIP() netip.Addr   { return netip.Addr{} }

func (b *loopbackBind) Open(port uint16) ([]conn.ReceiveFunc, uint16, error) {
	b.mu.Lock()
	defer b.mu.Unlock()
	if b.sock != nil {
		return nil, 0, conn.ErrBindAlreadyOpen
	}
	sock, err := net.ListenUDP("udp4", &net.UDPAddr{IP: net.IPv4(127, 0, 0, 1), Port: int(port)})
	if err != nil {
		return nil, 0, err
	}
	b.sock = sock
	receive := func(bufs [][]byte, sizes []int, eps []conn.Endpoint) (int, error) {
		n, from, err := sock.ReadFromUDPAddrPort(bufs[0])
		if err != nil {
			return 0, err
		}
		sizes[0], eps[0] = n, endpoint(from)
		return 1, nil
	}
	return []conn.ReceiveFunc{receive}, uint16(sock.LocalAddr().(*net.UDPAddr).Port), nil
}

func (b *loopbackBind) Close() error {
	b.mu.Lock()
	defer b.mu.Unlock()
	if b.sock == nil {
		return nil
	}
	err := b.sock.Close()
	b.sock = nil
	return err
}

func (b *loopbackBind) Send(bufs [][]byte, ep conn.Endpoint) error {
	b.mu.Lock()
	sock := b.sock
	b.mu.Unlock()
	if sock == nil {
		return net.ErrClosed
	}
	to, ok := ep.(endpoint)
	if !ok {
		return conn.ErrWrongEndpointType
	}
	for _, p := range bufs {
		if _, err := sock.WriteToUDPAddrPort(p, netip.AddrPort(to)); err != nil {
			return err
		}
	}
	return nil
}

func (b *loopbackBind) ParseEndpoint(s string) (conn.Endpoint, error) {
	a, err := netip.ParseAddrPort(s)
	return endpoint(a), err
}
func (b *loopbackBind) SetMark(uint32) error { return nil }
func (b *loopbackBind) BatchSize() int       { return 1 }

type reflector struct {
	dev *device.Device
	tun *reflectorTUN
}

// start listens on 127.0.0.1:port. clientPort is the ListenPort of the WireGuard app's tunnel:
// knowing it, this side opens the handshake. Otherwise the app would go on using the session of an
// earlier run of LocSim for up to 15 seconds.
func start(privateKey, clientKey string, port, clientPort uint16) (*reflector, error) {
	t := newReflectorTUN()
	silent := &device.Logger{Verbosef: device.DiscardLogf, Errorf: device.DiscardLogf}
	d := device.NewDevice(t, &loopbackBind{}, silent)
	err := d.IpcSet(fmt.Sprintf(
		"private_key=%s\nlisten_port=%d\npublic_key=%s\nendpoint=127.0.0.1:%d\npersistent_keepalive_interval=25\nallowed_ip=10.7.0.0/32\n",
		privateKey, port, clientKey, clientPort))
	if err == nil {
		err = d.Up()
	}
	if err != nil {
		d.Close()
		return nil, err
	}
	return &reflector{d, t}, nil
}

func (r *reflector) stop() { r.dev.Close() }

// connected: the WireGuard app has completed a handshake with this run.
func (r *reflector) connected() bool {
	state, err := r.dev.IpcGet()
	if err != nil {
		return false
	}
	for _, line := range strings.Split(state, "\n") {
		if v, ok := strings.CutPrefix(line, "last_handshake_time_sec="); ok {
			sec, _ := strconv.ParseInt(v, 10, 64)
			return sec > 0
		}
	}
	return false
}
