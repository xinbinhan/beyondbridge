package main

import (
	"context"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func TestUpdateHandoffRequiresReadyBeforeAcknowledgement(t *testing.T) {
	d := t.TempDir()
	ctx, cancel := context.WithTimeout(context.Background(), time.Second)
	defer cancel()
	ch := make(chan error, 1)
	go func() { ch <- waitDarwinUpdateHandoff(ctx, d, true) }()
	if _, e := os.Stat(filepath.Join(d, darwinUpdateAckFile)); !os.IsNotExist(e) {
		t.Fatal("premature ack")
	}
	ready := filepath.Join(d, darwinUpdateReadyFile)
	if e := os.WriteFile(ready+".tmp", []byte("0\n"), 0644); e != nil {
		t.Fatal(e)
	}
	if e := os.Rename(ready+".tmp", ready); e != nil {
		t.Fatal(e)
	}
	if e := <-ch; e != nil {
		t.Fatal(e)
	}
	if _, e := os.Stat(filepath.Join(d, darwinUpdateAckFile)); e != nil {
		t.Fatal(e)
	}
}
func TestUpdateHandoffRejectsInvalidOrUnprivilegedWorker(t *testing.T) {
	for _, uid := range []string{"invalid", "-1", "501"} {
		t.Run(uid, func(t *testing.T) {
			d := t.TempDir()
			if e := os.WriteFile(filepath.Join(d, darwinUpdateReadyFile), []byte(uid), 0644); e != nil {
				t.Fatal(e)
			}
			if e := waitDarwinUpdateHandoff(context.Background(), d, true); e == nil {
				t.Fatal("accepted unsafe uid")
			}
			if _, e := os.Stat(filepath.Join(d, darwinUpdateAbortFile)); e != nil {
				t.Fatal("missing abort")
			}
			if _, e := os.Stat(filepath.Join(d, darwinUpdateAckFile)); !os.IsNotExist(e) {
				t.Fatal("unsafe ack")
			}
		})
	}
}
func TestUpdateHandoffReportsFailureBeforeAck(t *testing.T) {
	d := t.TempDir()
	for n, s := range map[string]string{darwinUpdateReadyFile: "0", darwinUpdateFailedFile: "127", "launch.log": "worker could not execute"} {
		if e := os.WriteFile(filepath.Join(d, n), []byte(s), 0644); e != nil {
			t.Fatal(e)
		}
	}
	e := waitDarwinUpdateHandoff(context.Background(), d, true, filepath.Join(d, "launch.log"))
	if e == nil || !strings.Contains(e.Error(), "worker could not execute") {
		t.Fatalf("missing reason: %v", e)
	}
	if _, e := os.Stat(filepath.Join(d, darwinUpdateAckFile)); !os.IsNotExist(e) {
		t.Fatal("acknowledged failure")
	}
}
func TestUpdateHandoffTimeoutCancels(t *testing.T) {
	d := t.TempDir()
	ctx, cancel := context.WithTimeout(context.Background(), 40*time.Millisecond)
	defer cancel()
	if e := waitDarwinUpdateHandoff(ctx, d, true); e == nil {
		t.Fatal("missing timeout")
	}
	if _, e := os.Stat(filepath.Join(d, darwinUpdateAbortFile)); e != nil {
		t.Fatal("missing abort")
	}
	if _, e := os.Stat(filepath.Join(d, darwinUpdateAckFile)); !os.IsNotExist(e) {
		t.Fatal("timeout acknowledged")
	}
}
func TestUpdateHandoffPortableWorker(t *testing.T) {
	d := t.TempDir()
	if e := os.WriteFile(filepath.Join(d, darwinUpdateReadyFile), []byte("501"), 0644); e != nil {
		t.Fatal(e)
	}
	if e := waitDarwinUpdateHandoff(context.Background(), d, false); e != nil {
		t.Fatal(e)
	}
}
