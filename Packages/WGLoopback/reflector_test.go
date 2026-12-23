package main

import (
	"bytes"
	"crypto/ecdh"
	"crypto/rand"
	"encoding/hex"
	"fmt"
	"io"
	"net"
	"net/netip"
	"testing"
	"time"

	"golang.zx2c4.com/wireguard/conn"
	"golang.zx2c4.com/wireguard/device"
	"golang.zx2c4.com/wireguard/tun/netstack"
)

func must(t *testing.T, err error) {
	t.Helper()
	if err != nil {
		t.Fatal(err)
	}
}

func key(t *testing.T) (string, string) {
	k, err := ecdh.X25519().GenerateKey(rand.Reader)
	must(t, err)
	return hex.EncodeToString(k.Bytes()), hex.EncodeToString(k.PublicKey().Bytes())
}

func freePort(t *testing.T) uint16 {
	c, err := net.ListenPacket("udp4", "127.0.0.1:0")
	must(t, err)
	defer c.Close()
	return uint16(c.LocalAddr().(*net.UDPAddr).Port)
}

type setup struct {
	sk, cp           string
	port, clientPort uint16
	net              *netstack.Net
}

// client plays the WireGuard app with the configuration LocSim exports.
func client(t *testing.T) setup {
	sk, sp := key(t)
	ck, cp := key(t)
	s := setup{sk: sk, cp: cp, port: freePort(t), clientPort: freePort(t)}
	ct, n, err := netstack.CreateNetTUN([]netip.Addr{netip.AddrFrom4(deviceAddr)}, nil, mtu)
	must(t, err)
	d := device.NewDevice(ct, conn.NewDefaultBind(), device.NewLogger(device.LogLevelSilent, ""))
	must(t, d.IpcSet(fmt.Sprintf("private_key=%s\nlisten_port=%d\npublic_key=%s\nendpoint=127.0.0.1:%d\nallowed_ip=10.7.0.1/32\n",
		ck, s.clientPort, sp, s.port)))
	must(t, d.Up())
	t.Cleanup(d.Close)
	s.net = n
	return s
}

func echo(t *testing.T, n *netstack.Net, port uint16) {
	t.Helper()
	l, err := n.ListenTCPAddrPort(netip.AddrPortFrom(netip.AddrFrom4(deviceAddr), port))
	must(t, err)
	defer l.Close()
	from := make(chan string, 1)
	go func() {
		c, err := l.Accept()
		if err != nil {
			return
		}
		from <- c.RemoteAddr().(*net.TCPAddr).IP.String()
		io.Copy(c, c)
		c.Close()
	}()
	c, err := n.DialTCPAddrPort(netip.AddrPortFrom(netip.AddrFrom4(peerAddr), port))
	must(t, err)
	defer c.Close()
	c.SetDeadline(time.Now().Add(20 * time.Second))
	begin := time.Now()
	defer func() { t.Logf("port %d: 1 MiB both ways in %v", port, time.Since(begin)) }()
	msg := make([]byte, 1<<20)
	rand.Read(msg)
	go c.Write(msg)
	got := make([]byte, len(msg))
	_, err = io.ReadFull(c, got)
	must(t, err)
	if !bytes.Equal(got, msg) {
		t.Fatal("data differs")
	}
	if ip := <-from; ip != "10.7.0.1" {
		t.Fatalf("service saw %s", ip)
	}
}

func waitConnected(t *testing.T, r *reflector) time.Duration {
	t.Helper()
	begin := time.Now()
	for !r.connected() {
		if time.Since(begin) > 4*time.Second {
			t.Fatal("no handshake within 4 s")
		}
		time.Sleep(10 * time.Millisecond)
	}
	return time.Since(begin)
}

func TestServiceSeesPeer(t *testing.T) {
	t.Parallel()
	s := client(t)
	r, err := start(s.sk, s.cp, s.port, s.clientPort)
	must(t, err)
	defer r.stop()
	waitConnected(t, r)
	echo(t, s.net, 49152)
	echo(t, s.net, 60123)
}

// LocSim closed and opened again while WireGuard stays connected with the old session.
func TestRestartConnectsAtOnce(t *testing.T) {
	t.Parallel()
	s := client(t)
	for i := range 3 {
		r, err := start(s.sk, s.cp, s.port, s.clientPort)
		must(t, err)
		t.Logf("run %d: handshake after %v", i, waitConnected(t, r))
		echo(t, s.net, 49152+uint16(i)) // the test stack holds a closed port for a while
		r.stop()
	}
}

func TestWrongKeyNeverConnects(t *testing.T) {
	t.Parallel()
	s := client(t)
	_, other := key(t)
	r, err := start(s.sk, other, s.port, s.clientPort)
	must(t, err)
	defer r.stop()
	time.Sleep(2 * time.Second)
	if r.connected() {
		t.Fatal("connected with a wrong key")
	}
}

func TestListensOnLoopbackOnly(t *testing.T) {
	t.Parallel()
	s := client(t)
	r, err := start(s.sk, s.cp, s.port, s.clientPort)
	must(t, err)
	defer r.stop()
	addrs, _ := net.InterfaceAddrs()
	for _, a := range addrs {
		ip := a.(*net.IPNet).IP
		if ip.To4() == nil || ip.IsLoopback() {
			continue
		}
		c, err := net.ListenUDP("udp4", &net.UDPAddr{IP: ip, Port: int(s.port)})
		if err != nil {
			t.Fatalf("port taken on %s: %v", ip, err)
		}
		c.Close()
	}
}

func TestReflectDropsOtherPackets(t *testing.T) {
	base := make([]byte, 40)
	base[0], base[9] = 0x45, tcp
	copy(base[12:], deviceAddr[:])
	copy(base[16:], peerAddr[:])
	if !reflect(bytes.Clone(base)) {
		t.Fatal("valid packet dropped")
	}
	for name, change := range map[string]func(p []byte) []byte{
		"udp":         func(p []byte) []byte { p[9] = 17; return p },
		"ipv6":        func(p []byte) []byte { p[0] = 0x60; return p },
		"source":      func(p []byte) []byte { p[15] = 9; return p },
		"destination": func(p []byte) []byte { p[19] = 9; return p },
		"short":       func(p []byte) []byte { return p[:19] },
	} {
		if reflect(change(bytes.Clone(base))) {
			t.Errorf("%s was reflected", name)
		}
	}
}
