# Jump return verification and JWKS refresh limits

Deferred after the static review of Governance at `29d72ed24acd70722f83a2f06ef61db0a4225276` on
2026-11-18.

## Finding

Base APP and Base ORG verify a Jump return before their shared IP request limit. The verification
callback renders an error or redirects the browser, ending the callback chain before the request is
counted. Tech ORG declares its request limit before the same verification callback.
[Base APP callback order](../../app/controllers/base/app/application_controller.rb#L63) ·
[Base ORG callback order](../../app/controllers/base/org/application_controller.rb#L64) ·
[Tech ORG callback order](../../app/controllers/tech/org/application_controller.rb#L49) ·
[Return handling](../../app/controllers/concerns/jump_rt_return_verification.rb#L15)

Key selection takes place before the signature can be checked. If a key identifier is absent from
the current set, the verifier deletes the cached set and synchronously fetches a replacement from
the configured Jump issuer. The negative cache covers one identifier for five seconds. Concurrent
misses and misses for different identifiers have no shared refresh budget. A failed refresh also
leaves the previously usable set unavailable to other requests. This can consume application workers
and outbound capacity during legitimate sign-in navigation. Signature, issuer, audience and target
checks still govern token acceptance.
[Verifier and cache handling](../../app/values/jump_rt_return_verifier.rb#L102) ·
[Signature and claims](../../app/values/security_jwt_jump_rt_token_codec.rb#L63)

The verifier bounds the compact token, HTTP timeouts, response bytes and number of keys. The
existing test covers a repeated miss for one identifier. Production traffic, worker occupancy and
edge limits were outside the static review.
[Bounds and fetch](../../app/values/jump_rt_return_verifier.rb#L13) ·
[Same-identifier cache test](../../test/services/jump_rt/return_verifier_test.rb#L375)

## Deferred decision

Decide where to account for requests and how to share refresh work per issuer across workers.
Evaluate continued verification with a previously validated set during an upstream outage, subject
to key revocation and a defined maximum age. Any future verification should cover an ordinary key
rotation, concurrent misses, unavailable key storage and revoked keys. Governance's OP JWKS client
already coordinates issuer-level refreshes and provides a comparison point.
[OP JWKS lookup](../../app/adapters/oidc_op_jwks_client.rb#L76) ·
[Earlier JWKS follow-up](../../plans/backlog/jwt-jwks-security-review-followups.md) ·
[Rails and Jump rate-limit coordination](../../plans/backlog/rails-jump-rate-limit-coordination.md)

## 2026-11-20 review follow-up

Static review of `e616456d9cda9fbe525b602c53b429a3595d0f72` with local changes. Deployment reachability, runtime exploitation and remediation were unverified.

### Jump JWKS refresh

Medium priority, low to medium difficulty depending on ingress. Synchronous key refresh can run before the Base throttle. Aggregate and limit refresh per issuer and retain validated keys until the replacement is validated. [jump_rt_return_verifier.rb](../../app/values/jump_rt_return_verifier.rb).
