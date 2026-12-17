## 2026-12-17 the factory's pages (from rainbow-cat)

Every document in `~/me/factory` is served as a page by its entry, `main.bsx`, run as a user service on each machine at port 7337, this one listening on itself alone, see the comment on `factory-server` in `justfile`.

- [ ] `git -C ~/me/factory pull`, brings the factory's `main.bsx` if this machine's sync has not yet
- [ ] `just factory-server silver-fox`, writes and starts `factory-server.service`; if it says no beet is on PATH, `just install-cli` in `~/me/beet` first

Verify: `curl -sf -o /dev/null http://localhost:7337/README && echo ok` prints ok, `ss -ltn | grep 7337` lists `127.0.0.1:7337` and nothing wider, and a second `just factory-server silver-fox` prints only `PASS factory-server`.
