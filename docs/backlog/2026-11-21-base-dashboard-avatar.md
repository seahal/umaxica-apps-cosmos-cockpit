# Dashboard identity and private Avatar image self-calls

Open investigation. Based on the 2026-11-21 source review of Governance at
`29587eb1dd21ac3e400a1cefdc1da4b4b0abfff7` with local changes. Deployment reachability
and runtime behavior require confirmation unless an observation is stated below.

## Who

Signed-in Base App clients and Base Org operators with a selected context.

## What

Dashboard display identity and selected private images call the public Base HTTPS origin. These two calls use the public origin even in development.

## Where

- [roots_controller.rb](../../app/controllers/base/app/roots_controller.rb)
- [dashboard_avatar_images_controller.rb](../../app/controllers/base/org/dashboard_avatar_images_controller.rb)
- [avatar_authority_client.rb](../../app/adapters/avatar_authority_client.rb)

## When

On dashboard render and separate browser image requests.

## Why

Dashboard and image delivery depend on a public network path back to Governance. The selected Avatar can change or lose eligibility between requests.

## How to investigate

Trace display and image independently. Identify local selection and authorized storage reads. Check stale selections, cross-user image access, private caching and any real storage dependency.

[Base RP boundary investigation index](2026-11-21-base-rp-boundary-index.md)
