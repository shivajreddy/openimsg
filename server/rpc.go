package main

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"io"
	"os/exec"
	"sync"
	"sync/atomic"
	"time"
)

type frame struct {
	ID     uint64          `json:"id"`
	Method string          `json:"method"`
	Result json.RawMessage `json:"result"`
	Error  json.RawMessage `json:"error"`
}

// Keep one signed imsg process and its database connection for all clients.
type rpc struct {
	mu       sync.Mutex
	sequence uint64
	input    *json.Encoder
	replies  chan frame
	version  atomic.Int64
	offline  atomic.Bool
}

func start(ctx context.Context) (*rpc, error) {
	cmd := exec.CommandContext(ctx, "imsg", "rpc")
	in, err := cmd.StdinPipe()
	if err != nil {
		return nil, err
	}
	out, err := cmd.StdoutPipe()
	if err != nil {
		return nil, err
	}
	if err = cmd.Start(); err != nil {
		return nil, err
	}
	r := &rpc{input: json.NewEncoder(in), replies: make(chan frame, 1)}
	r.version.Store(time.Now().UnixNano())
	go func() {
		r.read(out)
		_ = in.Close()
		_ = cmd.Wait()
	}()
	var sub struct{ Subscription int }
	err = r.call(ctx, "watch.subscribe", map[string]int{"debounce_ms": 200}, &sub)
	if err != nil || sub.Subscription == 0 {
		return nil, errors.New("could not watch Messages; check imsg version and Full Disk Access")
	}
	return r, nil
}

func (r *rpc) read(out io.Reader) {
	defer close(r.replies)
	defer r.offline.Store(true)
	lines := bufio.NewScanner(out)
	lines.Buffer(nil, 16<<20)
	for lines.Scan() {
		var f frame
		if json.Unmarshal(lines.Bytes(), &f) != nil {
			return
		}
		if f.Method == "watch.overflow" || f.Method == "watch.error" {
			return
		}
		if f.Method == "message" {
			r.version.Add(1)
		} else if f.ID != 0 {
			r.replies <- f
		}
	}
}

// Serialize writes and consume their matching replies, including late replies after timeouts.
func (r *rpc) call(ctx context.Context, method string, params, result any) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	if ctx.Err() != nil {
		return ctx.Err()
	}
	r.sequence++
	if err := r.input.Encode(map[string]any{
		"jsonrpc": "2.0", "id": r.sequence, "method": method, "params": params,
	}); err != nil {
		return err
	}
	timer := time.NewTimer(16 * time.Second)
	defer timer.Stop()
	for {
		select {
		case f, ok := <-r.replies:
			if !ok {
				return io.EOF
			}
			if f.ID != r.sequence {
				continue
			}
			if len(f.Error) > 0 || len(f.Result) == 0 {
				return errors.New("imsg rejected the request")
			}
			return json.Unmarshal(f.Result, result)
		case <-ctx.Done():
			return ctx.Err()
		case <-timer.C:
			return context.DeadlineExceeded
		}
	}
}
