package util

import "core:time"

TimestampMs :: u64

// Get current time in.
timestamp_ms :: proc() -> u64 {
	nsec := i64(time.now()._nsec)
	// Only possible if system clock is set to before the UNIX epoch.
	// Which should never be the case on a normal system.
	if nsec <= 0 {
		return 0
	}

	return u64(nsec / i64(time.Millisecond))
}
