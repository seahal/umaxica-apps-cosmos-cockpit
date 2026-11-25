# Decide which production build artifacts the asset host publishes

The production-mode build produced **14 source maps**. All 14 embedded source text, and 13
referenced project files under `src`. Vite's `hidden` setting removes the discovery comment from the
JavaScript chunk and retains the map. The production image copies the complete Vite output. Rails
disables its own production static file server. Public disclosure therefore depends on which
artifacts the separate asset publisher uploads and serves. The review did not observe a public map,
a credential in a map or the contents of a deployed CDN. [Build setting](../../vite.config.ts#L33),
[image copy](../../Containerfile#L164),
[asset host and static serving](../../config/environments/production.rb#L193).

**Decision for the asset publisher.** Identify the upload manifest and the intended audience for
maps. If maps are needed for symbolication, consider a private destination and a public artifact
list limited to browser assets. A future build check can compare both artifact lists and verify that
an ordinary chunk is present in the public set and its source map is absent.

The build context separately excludes Git metadata, local environment files and Rails decryption
keys. The production Vite stage copies frontend inputs explicitly. These controls do not inspect the
text already embedded in a generated bundle or map. Inspecting the deployed bundle for unexpected
settings and confirming CDN access rules remain deployment checks.
[Build inputs](../../Containerfile#L110), [Docker exclusions](../../.dockerignore#L29),
[Podman exclusions](../../.containerignore#L31).
