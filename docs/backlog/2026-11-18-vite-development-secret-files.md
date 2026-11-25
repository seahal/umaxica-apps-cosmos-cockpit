# Keep local credentials outside the Vite development file server

**High priority.** The development setup puts private local settings inside a directory Vite allows
itself to serve. The audit checked the effective configuration without requesting a credential file.
Disclosure to another party has not been established.

The application sets the source root to `src`. Resolving the installed development configuration
showed `server.fs.strict = true` with the whole repository in `server.fs.allow`. The Ruby plugin
supplies that wider directory. Vite's default deny list covers `.env`, `.env.*`, common key
extensions and Git metadata. Neither `.envrc.credential` nor `.envrc.local` matches it. The host
setup guide designates both names for local settings. Git ignore rules and container build
exclusions govern different operations. [Vite configuration](../../vite.config.ts#L11),
[source root](../../config/vite.json), [locked plugin](../../bun.lock),
[local settings convention](../../README.md#L103).

**Decision for the development environment owner.** Consider relocating private settings outside the
served tree, narrowing the allowed directories to the inputs Vite needs, and explicitly excluding
the local credential filenames. Check the development proxy as well as the direct listener. A
closure check can use harmless marker files with the relevant names alongside an ordinary asset. The
markers should be inaccessible while the asset still loads.

External reach depends on the development tunnel and its access policy. If reviewing possible past
exposure, the relevant evidence is deployment history and access records, with secret values
omitted. [Development ingress](2026-11-18-development-ingress-and-diagnostics.md),
[existing credential storage proposal](2026-11-10-secrets-from-credentials-only.md).
