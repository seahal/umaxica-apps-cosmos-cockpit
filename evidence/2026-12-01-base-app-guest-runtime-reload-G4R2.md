# Base App guest runtime reload

HEAD: `987bf8f96c19e28f57c9b928bad0dc4e503b77a0`

The running Puma master served this working tree and predated the existing uncommitted guest
route-ownership fix in `lib/runtime_role.rb`. Before the restart, both the local origin and the
public guest URL returned HTTP 500 with `RuntimeRole::UnownedRoute`.

After verifying the master command and checkout, sent Puma `SIGUSR2` for a hot restart. A public
`curl` GET on `/guest?ri=jp` returned HTTP 200 with the Japanese guest dashboard title and the
`base/app/guests/show` Inertia page. All three JavaScript module entrypoints referenced by the
response returned HTTP 200 with JavaScript content types. The browser access host was unavailable,
so client-side rendering was not visually verified. No code was committed or pushed.
