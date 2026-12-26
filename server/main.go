// openimsgd serves one Mac user's existing Messages conversations over loopback.
package main

import (
	"context"
	"crypto/rand"
	"crypto/subtle"
	"encoding/json"
	"errors"
	"io"
	"log"
	"net/http"
	"os"
	"os/signal"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"time"
	"unicode/utf8"
)

type server struct {
	rpc   *rpc
	token string
	mu    sync.RWMutex
	chats map[string]int64
}

type request struct {
	ChatGUID string `json:"chatGuid"`
	Message  string `json:"message"`
	Limit    int    `json:"limit"`
}

func (s *server) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Cache-Control", "no-store")
	if r.Method != "POST" || r.Header.Get("Origin") != "" || r.URL.RawQuery != "" ||
		subtle.ConstantTimeCompare([]byte(r.Header.Get("Authorization")), []byte("Bearer "+s.token)) != 1 {
		http.Error(w, "unauthorized", http.StatusUnauthorized)
		return
	}
	if s.rpc.offline.Load() {
		http.Error(w, "restart the Mac relay", http.StatusServiceUnavailable)
		return
	}
	var p request
	raw, err := io.ReadAll(http.MaxBytesReader(w, r.Body, 64<<10))
	if err != nil || !utf8.Valid(raw) || json.Unmarshal(raw, &p) != nil || strings.TrimSpace(string(raw)) == "null" {
		http.Error(w, "invalid JSON", http.StatusBadRequest)
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 18*time.Second)
	defer cancel()
	var data any
	switch r.URL.Path {
	case "/api/v1/changes":
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(map[string]string{"version": strconv.FormatInt(s.rpc.version.Load(), 10)})
		return
	case "/api/v1/chat/query":
		data, err = s.list(ctx)
	case "/api/v1/message/query", "/api/v1/message/text":
		s.mu.RLock()
		id := s.chats[p.ChatGUID]
		s.mu.RUnlock()
		if id <= 0 {
			http.Error(w, "refresh conversations first", http.StatusNotFound)
			return
		}
		if r.URL.Path == "/api/v1/message/query" {
			if p.Limit < 1 || p.Limit > 60 {
				http.Error(w, "invalid limit", http.StatusBadRequest)
				return
			}
			data, err = s.history(ctx, id, p)
		} else {
			if strings.TrimSpace(p.Message) == "" || len(p.Message) > 16384 || strings.ContainsRune(p.Message, 0) {
				http.Error(w, "invalid text", http.StatusBadRequest)
				return
			}
			err = s.send(ctx, id, p)
		}
	default:
		http.NotFound(w, r)
		return
	}
	if err != nil {
		http.Error(w, "Messages request failed", http.StatusBadGateway)
		return
	}
	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(map[string]any{"status": 200, "data": data})
}

type chat struct {
	ID          int64  `json:"id"`
	Identifier  string `json:"identifier"`
	GUID        string `json:"guid"`
	Name        string `json:"name"`
	Contact     string `json:"contact_name"`
	DisplayName string `json:"display_name"`
	Unread      int    `json:"unread_count"`
}

func (s *server) list(ctx context.Context) ([]map[string]any, error) {
	var result struct{ Chats []chat }
	if err := s.rpc.call(ctx, "chats.list", map[string]int{"limit": 80}, &result); err != nil {
		return nil, err
	}
	ids := make(map[string]int64, len(result.Chats))
	rows := make([]map[string]any, 0, len(result.Chats))
	for _, c := range result.Chats {
		if c.ID <= 0 || c.GUID == "" {
			continue
		}
		ids[c.GUID] = c.ID
		name := c.DisplayName
		if name == "" {
			name = c.Contact
		}
		if name == "" {
			name = c.Name
		}
		rows = append(rows, map[string]any{
			"guid": c.GUID, "chatIdentifier": c.Identifier, "displayName": name, "unreadCount": c.Unread,
		})
	}
	s.mu.Lock()
	s.chats = ids
	s.mu.Unlock()
	return rows, nil
}

type message struct {
	GUID       string    `json:"guid"`
	ChatGUID   string    `json:"chat_guid"`
	FromMe     bool      `json:"is_from_me"`
	Text       string    `json:"text"`
	Sender     string    `json:"sender"`
	SenderName string    `json:"sender_name"`
	Created    time.Time `json:"created_at"`
	Unsent     string    `json:"unsent_at"`
}

func (s *server) history(ctx context.Context, id int64, p request) ([]map[string]any, error) {
	var result struct{ Messages []message }
	err := s.rpc.call(ctx, "messages.history", map[string]any{"chat_id": id, "limit": p.Limit}, &result)
	if err != nil {
		return nil, err
	}
	rows := make([]map[string]any, 0, len(result.Messages))
	for _, m := range result.Messages {
		if m.ChatGUID != p.ChatGUID {
			return nil, errors.New("chat changed")
		}
		if m.Unsent != "" {
			m.Text = "[Message unsent]"
		}
		row := map[string]any{"guid": m.GUID, "text": m.Text, "isFromMe": m.FromMe, "dateCreated": m.Created.UnixMilli()}
		if !m.FromMe {
			if m.SenderName != "" {
				m.Sender = m.SenderName
			}
			row["handle"] = map[string]string{"address": m.Sender}
		}
		rows = append(rows, row)
	}
	return rows, nil
}

func (s *server) send(ctx context.Context, id int64, p request) error {
	// A restored database can reuse row IDs. Verify the selection and send by exact GUID.
	var current chat
	if err := s.rpc.call(ctx, "chats.get", map[string]int64{"chat_id": id}, &current); err != nil {
		return err
	}
	if current.GUID != p.ChatGUID {
		return errors.New("chat changed")
	}
	var result struct{ OK bool }
	if err := s.rpc.call(ctx, "send", map[string]any{
		"chat_guid": current.GUID, "text": p.Message, "transport": "applescript", "allow_sms_fallback": false,
	}, &result); err != nil {
		return err
	}
	if !result.OK {
		return errors.New("send unconfirmed")
	}
	s.rpc.version.Add(1)
	return nil
}

func tokenPath(config string) string {
	dir := filepath.Join(config, "openimsg")
	// Existing installations keep their old token until the user rotates it.
	if _, err := os.Lstat(dir); errors.Is(err, os.ErrNotExist) {
		legacy := filepath.Join(config, "Wisp", "token")
		if _, err := os.Lstat(legacy); err == nil {
			return legacy
		}
	}
	return filepath.Join(dir, "token")
}

func credential(path string) (string, error) {
	if err := os.MkdirAll(filepath.Dir(path), 0700); err != nil {
		return "", err
	}
	f, err := os.OpenFile(path, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0600)
	if err == nil {
		_, err = f.WriteString(rand.Text() + rand.Text())
		if closeErr := f.Close(); err == nil {
			err = closeErr
		}
	}
	if err != nil && !errors.Is(err, os.ErrExist) {
		return "", err
	}
	info, err := os.Lstat(path)
	if err != nil || !info.Mode().IsRegular() || info.Mode().Perm()&0077 != 0 || info.Size() < 32 || info.Size() > 128 {
		return "", errors.New("expected a private openimsg token file (mode 0600)")
	}
	b, err := os.ReadFile(path)
	return string(b), err
}

func run() error {
	config, err := os.UserConfigDir()
	if err != nil {
		return err
	}
	path := tokenPath(config)
	key, err := credential(path)
	if err != nil {
		return err
	}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	bridge, err := start(ctx)
	if err != nil {
		return err
	}
	httpd := &http.Server{
		Addr: "127.0.0.1:8787", Handler: &server{token: key, rpc: bridge},
		ReadTimeout: 5 * time.Second, WriteTimeout: 25 * time.Second, IdleTimeout: 60 * time.Second,
		MaxHeaderBytes: 8192,
	}
	go func() {
		<-ctx.Done()
		_ = httpd.Close()
	}()
	log.Printf("openimsg listening on 127.0.0.1:8787; token in %s", path)
	if err := httpd.ListenAndServe(); !errors.Is(err, http.ErrServerClosed) {
		return err
	}
	return nil
}

func main() {
	if err := run(); err != nil {
		log.Fatal(err)
	}
}
