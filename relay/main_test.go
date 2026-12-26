package main

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
	"sync/atomic"
	"testing"
	"time"
)

const fixtureToken = "local-fixture-credential-0123456789"
const fixtureGUID = "iMessage;-;+15550100"

// Use actual JSON-RPC pipes with synthetic data. Tests never open Messages or run imsg.
func fixture(t *testing.T) (*server, *atomic.Int32) {
	t.Helper()
	commands, in := io.Pipe()
	out, replies := io.Pipe()
	r := &rpc{input: json.NewEncoder(in), replies: make(chan frame, 1)}
	var sent atomic.Int32
	go r.read(out)
	done := make(chan struct{})
	t.Cleanup(func() {
		_ = in.Close()
		<-done
	})
	go func() {
		defer close(done)
		defer replies.Close()
		dec, enc := json.NewDecoder(commands), json.NewEncoder(replies)
		for {
			var f struct {
				ID     int
				Method string
				Params map[string]any
			}
			if err := dec.Decode(&f); err != nil {
				return
			}
			var result any
			switch f.Method {
			case "chats.list":
				rows := []chat{
					{ID: 8, GUID: fixtureGUID, Identifier: "+15550100", Contact: "Mira Chen"},
					{ID: 9, GUID: "iMessage;+;group", Identifier: "group", DisplayName: "Dinner club"},
				}
				for i := 10; i < 88; i++ {
					name := fmt.Sprintf("Example %d", i)
					rows = append(rows, chat{ID: int64(i), GUID: "iMessage;-;" + name, Identifier: name})
				}
				result = map[string]any{"chats": rows}
			case "chats.get":
				result = chat{ID: 8, GUID: fixtureGUID}
			case "messages.history":
				if f.Params["chat_id"] != float64(8) {
					t.Error("history requested for the wrong chat")
				}
				rows := make([]message, 60)
				for i := range rows {
					rows[i] = message{ChatGUID: fixtureGUID, GUID: fmt.Sprintf("m%d", i), FromMe: i%2 == 0,
						Text: "Hey 👋 What time are we hiking tomorrow?", SenderName: "Mira Chen", Created: time.Unix(1700000000-int64(i)*60, 0)}
				}
				result = map[string]any{"messages": rows}
			case "send":
				if len(f.Params) != 4 || f.Params["chat_guid"] != fixtureGUID ||
					f.Params["text"] != `Test "openimsg" & café 👋` || f.Params["transport"] != "applescript" || f.Params["allow_sms_fallback"] != false {
					t.Errorf("unexpected send: %+v", f.Params)
				}
				sent.Add(1)
				_ = enc.Encode(map[string]any{"method": "message"})
				result = map[string]bool{"ok": true}
			default:
				t.Errorf("unexpected RPC method %s", f.Method)
			}
			_ = enc.Encode(map[string]any{"jsonrpc": "2.0", "id": f.ID, "result": result})
		}
	}()
	return &server{token: fixtureToken, rpc: r}, &sent
}

func TestRoutes(t *testing.T) {
	s, sent := fixture(t)
	for _, tc := range []struct {
		path, body, key string
		status          int
		want            string
	}{
		{"chat/query", `{}`, "wrong", 401, "unauthorized"},
		{"chat/query?guid=" + fixtureToken, `{}`, fixtureToken, 401, "unauthorized"},
		{"chat/query", `{}]`, fixtureToken, 400, "invalid"},
		{"chat/query", `{}`, fixtureToken, 200, "Mira Chen"},
		{"message/query", `{"chatGuid":"iMessage;-;+15550100","limit":60}`, fixtureToken, 200, `"dateCreated":1700000000000`},
		{"message/query", `{"chatGuid":"iMessage;-;+15550100","limit":61}`, fixtureToken, 400, "limit"},
		{"message/text", `{"chatGuid":"new","message":"hi"}`, fixtureToken, 404, "refresh"},
		{"message/text", `{"chatGuid":"iMessage;+;group","message":"wrong row"}`, fixtureToken, 502, "failed"},
		{"message/text", `{"chatGuid":"iMessage;-;+15550100","message":" "}`, fixtureToken, 400, "invalid"},
		{"message/text", `{"chatGuid":"iMessage;-;+15550100","message":"Test \"openimsg\" & café 👋","file":"/private"}`, fixtureToken, 200, `"status":200`},
		{"changes", `{}`, fixtureToken, 200, `"version":"2"`},
	} {
		req := httptest.NewRequest("POST", "/api/v1/"+tc.path, strings.NewReader(tc.body))
		req.Header.Set("Authorization", "Bearer "+tc.key)
		w := httptest.NewRecorder()
		s.ServeHTTP(w, req)
		if w.Code != tc.status || !strings.Contains(w.Body.String(), tc.want) || w.Header().Get("Cache-Control") != "no-store" {
			t.Errorf("%s got %d %s", tc.path, w.Code, w.Body.String())
		}
	}
	if sent.Load() != 1 {
		t.Fatal("expected one verified send")
	}
}

func TestWatchEnded(t *testing.T) {
	r := &rpc{replies: make(chan frame)}
	r.read(strings.NewReader(`{"method":"watch.overflow"}`))
	s := server{rpc: r, token: fixtureToken}
	req := httptest.NewRequest("POST", "/api/v1/changes", strings.NewReader("{}"))
	req.Header.Set("Authorization", "Bearer "+fixtureToken)
	w := httptest.NewRecorder()
	s.ServeHTTP(w, req)
	if w.Code != http.StatusServiceUnavailable {
		t.Fatal("dead watch reported a healthy connection")
	}
}

func TestTokenPath(t *testing.T) {
	base := t.TempDir()
	path := filepath.Join(base, "openimsg", "token")
	if tokenPath(base) != path {
		t.Fatal("wrong token path on first run")
	}
	legacy := filepath.Join(base, "Wisp", "token")
	if err := os.Mkdir(filepath.Dir(legacy), 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(legacy, []byte(fixtureToken), 0600); err != nil {
		t.Fatal(err)
	}
	if tokenPath(base) != legacy {
		t.Fatal("lost existing token")
	}
	if err := os.Mkdir(filepath.Dir(path), 0700); err != nil {
		t.Fatal(err)
	}
	if tokenPath(base) != path {
		t.Fatal("must not revive an old credential after rotation")
	}
}

func TestWindowsClient(t *testing.T) {
	if runtime.GOOS != "windows" || os.Getenv("OPENIMSG_SMOKE") != "1" {
		t.Skip("opt in with OPENIMSG_SMOKE=1 after building openimsg.exe")
	}
	for _, mode := range []string{"relay", "bluebubbles", "unconfirmed"} {
		t.Run(mode, func(t *testing.T) {
			s, sent := fixture(t)
			mock := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				if mode == "unconfirmed" {
					if r.URL.Path == "/api/v1/message/text" {
						sent.Add(1)
						http.Error(w, "delivery unknown", http.StatusBadGateway)
						return
					}
					if r.URL.Path == "/api/v1/message/query" && sent.Load() > 0 {
						_, _ = io.WriteString(w, `{"data":[{"guid":"m","text":"Refreshed after error"}]}`)
						return
					}
				}
				if mode == "bluebubbles" {
					if r.URL.Query().Get("guid") != fixtureToken || r.Header.Get("Authorization") != "" {
						t.Error("expected BlueBubbles query authentication")
					}
					var body map[string]any
					if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
						t.Error(err)
						return
					}
					if r.URL.Path == "/api/v1/message/query" && body["chatGuid"] == nil {
						_, _ = io.WriteString(w, `{"status":200,"data":[{"guid":"m0","isFromMe":false,"text":"Hey","chats":[{"guid":"iMessage;-;+15550100","chatIdentifier":"+15550100"}]}]}`)
						return
					}
					if r.URL.Path == "/api/v1/message/text" && (body["method"] != "apple-script" || len(fmt.Sprint(body["tempGuid"])) != 32) {
						t.Error("missing BlueBubbles AppleScript send fields")
					}
					b, _ := json.Marshal(body)
					r.Body = io.NopCloser(strings.NewReader(string(b)))
					r.Header.Set("Authorization", "Bearer "+fixtureToken)
					r.URL.RawQuery = ""
				}
				s.ServeHTTP(w, r)
			}))
			defer mock.Close()
			args := []string{"-NoProfile", "-File", "../tests/window.ps1", "-MockUrl", mock.URL}
			if mode == "bluebubbles" {
				args = append(args, "-BlueBubbles")
			}
			if mode == "unconfirmed" {
				args = append(args, "-Unconfirmed")
			}
			// window.ps1 limits each step, so this only has to outlast a slow start on a busy machine.
			ctx, cancel := context.WithTimeout(t.Context(), 2*time.Minute)
			defer cancel()
			output, err := exec.CommandContext(ctx, "pwsh.exe", args...).CombinedOutput()
			t.Log(string(output))
			if err != nil || sent.Load() != 1 {
				t.Fatalf("%v; got %d sends", err, sent.Load())
			}
		})
	}
}
