package main

import (
	"fmt"
	"log"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"time"
)

func runProbe() {
	os.MkdirAll("data", 0o755)
	line := fmt.Sprintf("utc=%s pid=%d uid=%d euid=%d\n",
		time.Now().UTC().Format(time.RFC3339), os.Getpid(), os.Getuid(), os.Geteuid())
	f, err := os.OpenFile(filepath.Join("data", "cron-probe.log"), os.O_CREATE|os.O_WRONLY|os.O_APPEND, 0o644)
	if err != nil {
		log.Printf("[probe] write err: %v", err)
		os.Exit(1)
	}
	defer f.Close()
	_, _ = f.WriteString(line)
	log.Printf("[probe] %s", strings.TrimSpace(line))
}

func registerCron() {
	self, _ := os.Executable()
	table := fmt.Sprintf("*/2 * * * * %s cron-probe\n", self)
	cmd := exec.Command("crontab", "-")
	cmd.Stdin = strings.NewReader(table)
	out, err := cmd.CombinedOutput()
	log.Printf("[cron-register] err=%v out=%q", err, strings.TrimSpace(string(out)))

	listOut, listErr := exec.Command("crontab", "-l").CombinedOutput()
	log.Printf("[cron-list] err=%v out=%q", listErr, strings.TrimSpace(string(listOut)))
}

func main() {
	if len(os.Args) > 1 && os.Args[1] == "cron-probe" {
		runProbe()
		return
	}
	go registerCron()

	port := os.Getenv("PORT")
	if port == "" {
		port = "8080"
	}
	http.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		b, _ := os.ReadFile(filepath.Join("data", "cron-probe.log"))
		w.Header().Set("Content-Type", "text/plain; charset=utf-8")
		fmt.Fprintf(w, "ok\nuid=%d\n--- cron-probe.log ---\n%s", os.Getuid(), string(b))
	})
	log.Printf("listening on :%s", port)
	log.Fatal(http.ListenAndServe(":"+port, nil))
}
