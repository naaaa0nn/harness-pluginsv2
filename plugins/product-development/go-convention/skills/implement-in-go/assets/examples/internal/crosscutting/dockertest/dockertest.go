// Package dockertest は、テストのプロセスが止まれば必ず消える PostgreSQL を起動する。
package dockertest

import (
	"context"
	"fmt"
	"time"

	"github.com/containerd/errdefs"
	"github.com/moby/moby/api/types/container"
	"github.com/moby/moby/client"
	"github.com/ory/dockertest/v4"
)

const (
	image         = "postgres"
	version       = "18-alpine" // 本番とそろえる
	adminPassword = "sample"    // この container の中だけで使う
	startLimit    = 2 * time.Minute
	stopLimit     = 30 * time.Second
	// 標準入力が閉じたら終わる。テストのプロセスが SIGKILL で止まっても、container は残らない。
	entrypoint = "docker-entrypoint.sh postgres -c max_connections=$1 & read -t 60 _ && cat >/dev/null"
)

// Postgres は、このテストの実行だけが使う PostgreSQL である。
type Postgres struct {
	id     string
	host   string
	docker *client.Client
	held   client.HijackedResponse
}

// StartPostgres は、PostgreSQL を起動し、接続できるまで待つ。Docker に届かなければ失敗する。
func StartPostgres(ctx context.Context, maxConnections int, ping func(ctx context.Context, url string) error) (*Postgres, error) {
	docker, err := client.New(client.FromEnv)
	if err != nil {
		return nil, err
	}
	pool, err := dockertest.NewPool(ctx, "", dockertest.WithMobyClient(docker))
	if err != nil {
		return nil, err
	}
	resource, err := pool.Run(ctx, image, dockertest.WithTag(version), dockertest.WithoutReuse(),
		dockertest.WithEnv([]string{"POSTGRES_PASSWORD=" + adminPassword}),
		dockertest.WithLabels(map[string]string{"com.example.library": "test"}),
		dockertest.WithEntrypoint([]string{"sh", "-c", entrypoint, "sh", fmt.Sprint(maxConnections)}),
		dockertest.WithContainerConfig(func(c *container.Config) { c.OpenStdin, c.StdinOnce = true, true }),
		dockertest.WithHostConfig(func(h *container.HostConfig) {
			h.AutoRemove = true
			h.Tmpfs = map[string]string{"/var/lib/postgresql": "rw"}
		}))
	if err != nil {
		return nil, err
	}
	attached, err := docker.ContainerAttach(ctx, resource.ID(), client.ContainerAttachOptions{Stream: true, Stdin: true})
	if err != nil {
		return nil, err
	}
	started := &Postgres{id: resource.ID(), host: resource.GetHostPort("5432/tcp"), docker: docker, held: attached.HijackedResponse}
	if _, err := started.held.Conn.Write([]byte("\n")); err != nil { // attach したことを知らせる
		return nil, err
	}
	err = dockertest.Retry(ctx, startLimit, 100*time.Millisecond, func() error {
		attemptCtx, cancel := context.WithTimeout(ctx, 2*time.Second)
		defer cancel()
		return ping(attemptCtx, started.AdminURL("postgres"))
	})
	if err != nil {
		return nil, fmt.Errorf("PostgreSQL の準備が整わない: %w", err)
	}
	return started, nil
}

// AdminURL は、管理者の接続先を返す。
func (p *Postgres) AdminURL(database string) string {
	return p.URL(database, "postgres", adminPassword)
}

// URL は、指定したロールの接続先を返す。
func (p *Postgres) URL(database, role, password string) string {
	return fmt.Sprintf("postgres://%s:%s@%s/%s?sslmode=disable", role, password, p.host, database)
}

// Stop は、標準入力を閉じ、container が消えるまで待つ。
func (p *Postgres) Stop(ctx context.Context) error {
	p.held.Close()
	return dockertest.Retry(ctx, stopLimit, 50*time.Millisecond, func() error {
		_, err := p.docker.ContainerInspect(ctx, p.id, client.ContainerInspectOptions{})
		if errdefs.IsNotFound(err) {
			return nil
		}
		return fmt.Errorf("container %s がまだ残っている: %w", p.id, err)
	})
}
