package ipc

import "base:runtime"
import "core:c"
import "core:c/libc"
import "core:encoding/json"
import "core:fmt"
import "core:log"
import "core:os"
import "core:slice"
import "core:strings"
import "core:sys/posix"

import t "../../types"

@(private)
g_tunnel_count := 0

// Lazily match PATH_MAX for linux.
IpcFixedBuf :: t.FixedText(4096)

IpcTunnel :: struct {
	fd:   posix.FD,
	path: cstring,
}

IpcMsg :: struct {
	event: string,
	cmd:   string,
	code:  int,
	cwd:   string,
}

log_sock_err :: proc(prefix: string) {
	err := posix.errno()
	if err != .EAGAIN && err != .EWOULDBLOCK {
		log.errorf("%s: (%s)", prefix, libc.strerror(i32(err)))
	}
}

// Sets up the unix socket for shell integration.
ipc_init :: proc() -> ^IpcTunnel {
	tun := new(IpcTunnel)

	runtime_dir := libc.getenv("XDG_RUNTIME_DIR")
	if runtime_dir == "" {
		runtime_dir = "/tmp"
	}

	pid := posix.getpid()
	path_str := fmt.aprintf("%s/modtty-%d_%d.sock", runtime_dir, pid, g_tunnel_count)
	defer delete(path_str)

	tun.path = strings.clone_to_cstring(path_str)

	fd := posix.socket(.UNIX, .STREAM, {})
	if fd == -1 {
		free(tun)
		return nil
	}

	// Set non-blocking & close-on-exec so child shell doesn't inherit it.
	flags := posix.fcntl(fd, .GETFL)
	posix.fcntl(fd, .SETFL, flags | i32(posix.O_NONBLOCK))

	fd_flags := posix.fcntl(fd, .GETFD)
	posix.fcntl(fd, .SETFD, fd_flags | i32(posix.FD_CLOEXEC))

	posix.unlink(tun.path)

	addr: posix.sockaddr_un
	addr.sun_family = .UNIX
	copy(addr.sun_path[:], path_str)

	if posix.bind(fd, cast(^posix.sockaddr)&addr, size_of(addr)) != .OK {
		posix.close(fd)
		free(tun)
		return nil
	}

	if posix.listen(fd, 8) != .OK {
		posix.close(fd)
		free(tun)
		return nil
	}

	g_tunnel_count += 1
	tun.fd = fd
	log.debugf("IpcTunnel init: %v", tun)
	return tun
}

ipc_recv_msg :: proc(
	ipc_server: ^IpcTunnel,
	cwd_buf: ^IpcFixedBuf,
	cmd_buf: ^IpcFixedBuf,
) -> bool {
	if ipc_server == nil || ipc_server.fd < 0 do return false

	raw_packet: [512]u8
	updated := false

	for {
		// Everytime we need to accept the connection as we use a single netcat command.
		client_fd := posix.accept(ipc_server.fd, nil, nil)
		if client_fd < 0 {
			log_sock_err("accept")
			break
		}
		// We accept a maximum number of 8 concurrent connections so we need to cleanup.
		defer posix.close(client_fd)

		n := posix.recvfrom(client_fd, &raw_packet[0], len(raw_packet), {}, nil, nil)
		if n <= 0 {
			log_sock_err("recvfrom")
			break
		} else if n == 0 do break

		msg: IpcMsg
		if json.unmarshal(raw_packet[:n], &msg, allocator = context.temp_allocator) != nil {
			log.infof("unmarshall fail %v", n)
			continue
		}

		log.infof("Shell IPC message received: %v", msg)

		if len(msg.cwd) > 0 {
			t.set_text(cwd_buf, msg.cwd)
		}
		if len(msg.cmd) > 0 {
			t.set_text(cmd_buf, msg.cmd)
		}
		updated = true
	}

	return updated
}


ipc_destroy :: proc(tun: ^IpcTunnel) {
	if tun != nil {
		if tun.fd != -1 {
			posix.close(tun.fd)
			tun.fd = -1
		}

		if tun.path != nil {
			posix.unlink(tun.path)
			delete(tun.path)
		}

		free(tun)
	}
}
