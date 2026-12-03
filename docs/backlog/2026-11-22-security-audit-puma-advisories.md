# Unpatched `puma 8.0.2` security advisories (7 GHSAs)

Status: open (High finding from 2026-11-22 security audit).
Baseline: `264e855205c4eaab1541f604ed69ff2fc9af6f3f` plus working tree.
Related: [`2026-11-18-puma-http-server-advisories.md`](2026-11-18-puma-http-server-advisories.md).

## Affected location

- `Gemfile.lock` (`puma (8.0.2)`)

## Observation

`bundle exec bundler-audit check` exits with status `1` and reports seven unpatched advisories on
`puma 8.0.2`, all fixed in `>= 8.0.3`:

- `GHSA-86xc-wrr9-xmmq`: `pumactl` does not verify the TLS identity of SSL control servers
- `GHSA-jm4r-w4xx-qxw7`: Graceful shutdown waits indefinitely on trickled request bodies
- `GHSA-m5xw-3hrw-qcmf`: Reactor timeout queue loses order, letting a slow client keep other
  connections open past their timeout
- `GHSA-r885-m39c-939g`: `ssl_cipher_filter` values containing `+` are decoded to a wider cipher
  list
- `GHSA-rf6g-xhmp-gm7v`: Accept loop retries without pausing when out of file descriptors, flooding
  the log
- `GHSA-x646-wp7c-h9mg`: Client that stops reading a TLS or file response holds a worker thread
  indefinitely
- `GHSA-xw3h-pgr9-3vg7`: Reactor blocks on `100 Continue` writes to clients that stop reading,
  stalling other connections

## Recommended remediation

Upgrade `puma` to `>= 8.0.3` and re-run `bundle exec bundler-audit check`.
