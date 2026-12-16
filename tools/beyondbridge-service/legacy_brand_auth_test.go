package tunnel

import (
	"strings"
	"testing"
)

func TestUninitializedHostRejectsDelayedPunchCallbacks(t *testing.T) {
	host := &HostService{cfg: HostConfig{Token: "known-test-token"}}
	if !host.isStrictAllowlistActive() {
		t.Fatal("missing trust store must fail closed")
	}
	if _, _, _, ok := host.resolveAggressivePunchAuth(strings.Repeat("A", 64), ""); ok {
		t.Fatal("uninitialized host authorized a peer")
	}
	if _, _, ok := host.verifyPunchCoordForPeer(&ControlPacket{}, strings.Repeat("A", 64)); ok {
		t.Fatal("uninitialized host accepted coordination")
	}
}
