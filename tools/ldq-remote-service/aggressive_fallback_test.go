package tunnel

import (
	"context"
	"net"
	"reflect"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"
)

// Reproduce a stale hard_sym host classification: reverse scans never get a
// response, while opening a client socket pool does create a reachable pinhole.
// All packets stay on loopback; public STUN and signaling are disabled.
func TestAggressiveDualHardSymFallback(t *testing.T) {
	for _, scenario := range []string{"fallback", "host_pool_success", "late_host_pool_success", "second_client_pool_success", "cancel_after_host_pool", "cancel_after_client_pool"} {
		t.Run(scenario, func(t *testing.T) {
			host, err := net.ListenUDP("udp4", &net.UDPAddr{IP: net.IPv4(127, 0, 0, 1)})
			if err != nil {
				t.Fatal(err)
			}
			target := host.LocalAddr().(*net.UDPAddr)
			previousPorts := testHardSymPortTable
			testHardSymPortTable = func() []uint16 { return []uint16{uint16(target.Port)} }
			defer func() { testHardSymPortTable = previousPorts }()
			ctx, cancel := context.WithTimeout(context.Background(), 22*time.Second)
			defer cancel()
			const room, secret = "fallback-regression", "fallback-test-secret"
			clientFP, hostFP := strings.Repeat("A", 64), strings.Repeat("B", 64)
			var allowResponse atomic.Bool
			var hardPunchID atomic.Value
			hardPunchID.Store("")
			var wg sync.WaitGroup
			wg.Add(1)
			go func() {
				defer wg.Done()
				buf := make([]byte, 4096)
				for {
					n, remote, err := host.ReadFromUDP(buf)
					if err != nil {
						return
					}
					pkt, ok := decodeVerifiedPunchControl(buf[:n], room, clientFP, secret)
					if !ok || !allowResponse.Load() || pkt.Type != MsgPunchPing {
						continue
					}
					if (scenario == "fallback" || scenario == "second_client_pool_success") && pkt.PunchID != hardPunchID.Load().(string) {
						continue
					}
					pkt.Type = MsgPunchPong
					pkt.CertFP = hostFP
					pkt.Role = "host"
					SignControlPacket(&pkt, "ldq-punch", secret)
					if raw, err := encodeControlPacket(pkt); err == nil {
						_, _ = host.WriteToUDP(raw, remote)
					}
				}
			}()
			defer func() { _ = host.Close(); wg.Wait() }()
			var actions []string
			hostRounds, clientRounds := 0, 0
			result, _ := orchestrateAggressivePunchV4(ctx, aggressiveOrchestratorConfig{
				BindIP: "127.0.0.1", Room: room, ClientFP: clientFP,
				ExpectedHostFP: hostFP, PunchSecret: secret,
				DirectV4Targets: []*net.UDPAddr{target},
				NoUsableRelay:   true, STUNSpecs: []string{},
				ClientNAT: NATDetectionResult{Kind: NATHardSym},
				GetHostNAT: func() NATDetectionResult {
					return NATDetectionResult{Kind: NATHardSym, ObservedAddrs: []string{target.String()}}
				},
				SendPunchCoord: func(plan AggressivePunchPlan, _ bool) {
					actions = append(actions, plan.Action)
					if plan.Action == "host_pool" {
						hostRounds++
					}
					if plan.Action == "hard_sym" {
						clientRounds++
					}
					if plan.Action == "hard_sym" {
						hardPunchID.Store(plan.PunchID)
						if scenario == "fallback" || (scenario == "second_client_pool_success" && clientRounds == 2) {
							allowResponse.Store(true)
						}
					}
					if scenario == "late_host_pool_success" && hostRounds == 4 {
						allowResponse.Store(true)
					}
					if scenario == "host_pool_success" {
						allowResponse.Store(true)
					}
					if scenario == "cancel_after_host_pool" {
						cancel()
					}
					if scenario == "cancel_after_client_pool" && plan.Action == "hard_sym" {
						cancel()
					}
				},
			})
			if result != nil {
				defer result.conn.Close()
			}
			switch scenario {
			case "fallback":
				if result == nil {
					t.Fatalf("reverse-only strategy gave up without a working client-pool fallback; actions=%v", actions)
				}
				want := []string{"host_pool", "hard_sym"}
				if !reflect.DeepEqual(actions, want) {
					t.Fatalf("actions=%v, want %v", actions, want)
				}
				if result.remote.String() != target.String() || result.rttMs < 0 {
					t.Fatalf("unverified winning socket: %+v", result)
				}
			case "host_pool_success":
				if result == nil || !reflect.DeepEqual(actions, []string{"host_pool"}) {
					t.Fatalf("successful strategy must not escalate: actions=%v result=%v", actions, result)
				}
			case "late_host_pool_success", "second_client_pool_success":
				want := []string{"host_pool", "hard_sym", "host_pool", "host_pool", "host_pool"}
				if scenario == "second_client_pool_success" {
					want = append(want, "hard_sym")
				}
				if result == nil || !reflect.DeepEqual(actions, want) {
					t.Fatalf("remaining strategy budget must be retained: actions=%v want=%v result=%v", actions, want, result)
				}
			case "cancel_after_client_pool":
				if result != nil || !reflect.DeepEqual(actions, []string{"host_pool", "hard_sym"}) {
					t.Fatalf("canceled client pool must not escalate: actions=%v result=%v", actions, result)
				}
			case "cancel_after_host_pool":
				if result != nil || !reflect.DeepEqual(actions, []string{"host_pool"}) {
					t.Fatalf("canceled attempt must not escalate: actions=%v result=%v", actions, result)
				}
			}
		})
	}
}
