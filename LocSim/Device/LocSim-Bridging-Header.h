// Exported by Packages/WGLoopback/export.go, built by tools/build-wgloopback.sh.
#pragma once

int wgloopback_start(const char *private_key, const char *client_key, unsigned short port, unsigned short client_port);
void wgloopback_stop(void);
int wgloopback_connected(void);
unsigned long long wgloopback_packets(void);
