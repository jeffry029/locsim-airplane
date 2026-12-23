package main

import "C"

import "sync"

var (
	mu      sync.Mutex
	running *reflector
)

// Starts the reflector, replacing a running one. Keys are 64 hex digits. Returns 0 on success.
//
//export wgloopback_start
func wgloopback_start(privateKey, clientKey *C.char, port, clientPort C.ushort) C.int {
	mu.Lock()
	defer mu.Unlock()
	if running != nil {
		running.stop()
		running = nil
	}
	r, err := start(C.GoString(privateKey), C.GoString(clientKey), uint16(port), uint16(clientPort))
	if err != nil {
		return -1
	}
	running = r
	return 0
}

//export wgloopback_stop
func wgloopback_stop() {
	mu.Lock()
	defer mu.Unlock()
	if running != nil {
		running.stop()
		running = nil
	}
}

// 1 once the WireGuard app has completed a handshake with the running reflector.
//
//export wgloopback_connected
func wgloopback_connected() C.int {
	mu.Lock()
	defer mu.Unlock()
	if running != nil && running.connected() {
		return 1
	}
	return 0
}

// Packets sent back since the start.
//
//export wgloopback_packets
func wgloopback_packets() C.ulonglong {
	mu.Lock()
	defer mu.Unlock()
	if running == nil {
		return 0
	}
	return C.ulonglong(running.tun.count.Load())
}

func main() {}
