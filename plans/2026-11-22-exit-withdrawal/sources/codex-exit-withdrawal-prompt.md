# Codex 依頼: 退会処理と退会後専用ポータル exit の実装（Cockpit）

あなたは `seahal/umaxica-apps-cosmos-cockpit`（Rails）の実装担当です。元の要求仕様（以下「原仕様」。第 15〜17 節に受入試験 A〜X を含む）は次のファイルです。
`/tmp/claude-1000/-home-develop-Projects-ghq-github-com-seahal-umaxica-apps-cosmos-cockpit/a37ed44c-3e31-4e0c-9db9-872ec977b134/scratchpad/exit-withdrawal-original-spec.md`
このプロンプトは、原仕様に加えて事前調査の結果と、オーナーが確定した決定事項を伝えるものです。
原仕様と矛盾する点は、このプロンプトの「確定事項」を優先してください。

## 0. 作業開始時

- `AGENTS.md` と、Task Rule Index で該当する規約を読んでください（`generic/migrations.mdc`、`generic/data-shape-design.mdc`、`generic/testing.mdc`、`generic/rails-change-discipline.mdc` など）。
- ブランチ `hotfix`（調査時の HEAD は `ee7adee90d120666a83dc8d20065fa5b27773aa0`）には、利用者の未コミット差分が約 330 件あります。それらを上書き・巻き戻し・stash しないでください。
- テスト DB は 2026-11-22 にオーナー承認のうえ再構築済みです（`db/operations/db-workflow.md` の migrations-only 手順）。もう一度 reset が必要になった場合は、改めて承認を得てください。
- 構造ダンプ `db/app_zenith_structure.sql` には、利用者の未コミット変更がすでに入っています。再生成するときは開発 DB から行い、差分が今回のマイグレーション分だけであることを確認してください。

## 1. 前任者（Claude）が残した変更 — 最初に扱いを決めること

調査中に実装を始めてしまい、途中で止めました。次の変更が working tree とテスト DB に残っています。内容を確認し、採用するか、修正するか、取り消すかを決めてください。

- 新規マイグレーション（テスト DB の app_zenith には適用済み、開発 DB には未適用）
  - `db/app_principals_migrate/20261122083227_create_client_withdrawal_confirmations.rb`
  - `db/app_principals_migrate/20261122083235_create_client_exit_sessions.rb`
  - `db/app_principals_migrate/20261122083239_create_client_withdrawal_exports.rb`
- 変更したモデル（CANCELLED 状態の追加と、confirmation の関連付け）
  - `app/models/client_withdrawal_flow_status.rb`（`CANCELLED = 50` と DEFAULTS への追加）
  - `app/models/client_withdrawal_flow.rb`（STATUSES / TRANSITIONS への追加、`has_one :client_withdrawal_confirmation`）
  - `app/models/concerns/flow_withdrawal.rb`（`withdrawal_cancelled?` と `cancel_withdrawal!`）
  - `app/models/concerns/withdrawal_flow.rb`（`terminal_status_ids` に CANCELLED を追加）
- まだ作っていないもの: 上記テーブルに対応するモデルクラス、すべてのテスト。

取り消す場合はテスト DB を rollback してください（`RAILS_ENV=test bin/rails db:rollback:app_zenith STEP=3`）。

## 2. オーナーが確定した事項

### 2.1 永続化形状（data-shape 承認済み。変更する場合は Before/After を示して再承認を得ること）

1. `client_withdrawal_flow_statuses` に `CANCELLED=50` を追加する。遷移は REQUESTED→CANCELLED。準備段階での利用者による取消しを表し、FAILED とは区別する。参照行は `ReferenceRecord#ensure_defaults!` が投入する（マイグレーションに生 SQL の INSERT は書かない）。
2. `client_withdrawal_confirmations`（退会確定 1 件につき 1 行、全列 NOT NULL）
   - 列: `client_withdrawal_flow_id`（unique）、`client_id`、`cause`、`confirmed_at`、`recovery_available_at`、`early_termination_available_at`、`access_deadline_at`
   - `cause` は `self` / `forced` のどちらか。
   - `confirmed_at` は DB 時刻。その他の期限は確定時点のスナップショットとして保存する。
   - CHECK 制約で期限の順序を保証し、`access_deadline_at = confirmed_at + interval '744 hours'` とする。
3. `client_exit_sessions`
   - 列: `public_id`、`client_id`、`confirmation_id`、`token_digest`（bytea）、`status`、`expires_at`、`status_changed_at`
   - `status` は `active` / `signed_out` / `revoked` のいずれか。
4. `client_withdrawal_exports`
   - 列: `public_id`、`client_id`、`confirmation_id`、`status`、`requested_at`、`status_changed_at`
   - `status` は `requested` / `generating` / `ready` / `failed` / `withdrawn` のいずれか。
   - 1 つの confirmation に対して、未完了（requested / generating / ready）の export は 1 件まで（部分 unique index）。
   - 生成物は `client_withdrawal_export_files` に保存する。列は `export_id`（unique）、`payload`（AR 暗号化した JSON）、`byte_size`、`sha256`。
5. エクスポート JSON の形式:
   `{"format":"umaxica-withdrawal-export/1","generated_at":"…","account":{"public_id":"…","created_at":"…"},"emails":[{"address":"…"}],"telephones":[{"number":"…"}],"withdrawal":{"confirmed_at":"…","access_deadline_at":"…"}}`

   ファイルは DB に保存します。Active Storage は使いません。ストレージ直結の URL や標準の Blob 経路がそもそも存在しないので、認可を迂回される余地がないためです。配信は exit の Controller からだけ行ってください。

org にも同じ形状を `org_principals` 側（Operator 用）に用意する予定ですが、その形状の承認はまだです。

### 2.2 exit の本人確認

- 方針: exit で本人を確認する方法は、Access（`umaxica-apps-cosmos-access`）に飛ばしてパスキーのセレモニーを実行させる形とする。
- パスキーを exit で直接使えない理由: Access の `Webauthn::RelyingPartyConfig` は「RP ID = origin host（完全一致、親ドメイン不可）」を要求している。このため、既存のパスキーを exit.umaxica.app で直接使うことはできない。RP ID を広げることは禁止。
- 想定するフロー:
  1. exit が、退会手続きに結び付いた検証要求を作る。
  2. ブラウザを Access に遷移させ、Access のホストでパスキーのセレモニーを実行する。
  3. Access が Cockpit の既存の署名付き proof API に proof を送る。参考となる既存パターンは `ClientAuthenticationProofCommitter` と `/api/v0/client_authentication_proofs`。proof は purpose=exit とし、対象者、app/org、withdrawal、要求元、期限、一回限りの利用に結び付ける。
  4. exit が proof を一度だけ消費し、exit セッションを発行する。
- 通常ログインと OIDC は経由しない。
- Access 側の改修は別リポジトリなので、今回は行わない。Cockpit では受け口とセッション発行処理（`ExitSessionIssuer` 相当）を実装する。ただし Access 側が実装されるまで、exit のログインは「利用不可」として閉じておく。テストでは発行処理を直接呼んでセッションを作る。
- Access との契約案を `docs/` か `adr/` に文書化する。
- Cockpit が単独で検証できる手段はない。パスキーと email OTP の検証は Access が行う（email OTP はコードも Access が生成し、Cockpit はメール配送だけを担う）。TOTP は app だけで、登録している人も一部に限られる。org はパスキーしかない。認証手段を失った人への支援経路は存在しないので、運用上の対応として記録する。

## 3. 調査で判明した現行構成（実装の前に、現行 checkout で再確認すること）

### 認証と通常利用の判定

- Cockpit は RP であり、OP（Visa）や認証セレモニーは持っていない。
- 通常セッションが成立する場所は `BaseFapiCallback#complete_exchange` から `BaseFapiLoginFinalizer#call` までの間。
  - `account_refusal` は `withdrawal_in_progress?` に加えて `client_withdrawal_flows.active.exists?` でも拒否している。このため準備段階（REQUESTED）でもログインできない。原仕様に反するので修正が必要。
  - 拒否された場合は `interrupt` にリダイレクトされる。凍結者（「十分な本人確認に成功した場合」）だけを区別して、`render plain: "凍結されたアカウントです", status: :forbidden` を返す。判定は ID Token の検証と attempt の検証が済んだ後（`finish_locked` 内）で行う。例外が起きたときは従来どおり `interrupt` へ進め、凍結と誤表示しない。
  - `authentication_epoch` claim の照合が、退会前に開始した認証結果を弾く根拠になる。
- リクエストごとの判定は `BaseZenithIdentityResolver#resolve_actor!` で行われる。Client を writer から読み、`deactivated?` なら `WithdrawalRequired`、`!login_allowed?` なら `LoginBlocked` を返す。Base App のブラウザ経路と `AvatarAuthorityApiEndpoint` の API 経路の両方がこれを通る。
  - 凍結を判定する中心はここに置く。凍結時は、そのセッションを失効させ、Cookie を削除し、旧 www の退会画面には誘導しない。
- 既存の RP セッションの扱い:
  - `RpBaseAppSession` は rp_base_app という別 DB にある。
  - `IdentityAuthenticationStopRecorder` は、epoch の更新と `identity_authentication_events`（OP が適用する outbox）を記録する。Cockpit 内にはこれを消費する処理がない。
  - 退会確定の後に、該当主体の全 RP セッションを失効させる、再試行可能なジョブを追加する。参考になる既存処理は `RpCellSessionRevoker.record_inactive!` と `revoke_with_refresh_credential!`。
  - ジョブが失敗しても、Resolver が通常アクセスを拒否するので安全側に倒れる。
- Refresh は `BaseRpSessionRefreshOperation` で行われ、認証器の中で実行される。その後に Resolver が判定するので、更新されたセッションでも拒否できる。

### 退会ライフサイクル（`app/services/withdrawal_lifecycle.rb`）

- `suspend!` と `terminate!` は、`after_commit` の中で必ず `AccessOpDataUnavailableError` を raise する（過去レビュー指摘 1 は現在も残っている）。
- `suspend!` は、既存の `deactivated_at` や有限の `purge_eligible_at` を起点として流用している（原仕様第 6 節に反する）。既存テスト `test/services/withdrawal_lifecycle_test.rb` は、この挙動を前提にしているので書き換えが必要。
- `recover!` と `terminate!` はロックを取ってから DB 時刻と保全条件を再確認している（指摘 6）。この順序は維持する。
- 主体の分岐は `Client` だけで、それ以外は raise する（指摘 5）。Operator 用の退会フローのテーブルは存在しない。
- `ApplicationRecord.database_now` は `clock_timestamp()` を使う。トランザクション開始時刻ではないので、ロック取得後に読めば操作時点の時刻になる。Ruby の time helper では DB の時計は進まない。期限の判定は `now:` を受け取る純粋関数として切り出し、境界ちょうどの値はその純粋関数で試験する。DB 時刻を使った統合試験では、境界の直前と直後を確認する。
- 期限は秒の加算（744 時間）で計算する。`31.days` は暦日なので、DST のあるタイムゾーンでずれる。
- 時間設定は `Umaxica::Withdrawal::TimingPolicyValue` にある（復旧待機 1 時間、早期終了 7 日、保持 31 日。開発環境とテストでは ENV で上書きでき、本番では上書き禁止）。31 日のアクセス期限は上書きできない固定値として扱う。
- 退会確定時には、`purge_eligible_at` などの Client 列も、retention ジョブとの互換のために更新する。
- 2026-11-22 時点では、本番に退会確定済みのデータは事実上ない（`suspend!` が必ず例外で終わるため）。既存データの移行方針は、実 DB で確認してから記録する。

### 退会前チェックリスト

- Avatar: `AvatarLifecycle::Transition` には、アプリ内からの呼び出し元がない。所有者は `active→suspended` を行えない。
  - 「Avatar を停止する手段」は `plans/backlog/2026-10-19-withdrawal-avatar-preparation-and-restoration.md` で未決定のまま。
  - そのため、この主体が利用できる active な Avatar（`BaseSwitcherAuthority#available_avatars`）が 1 件でもあれば阻害とする。必要な対応は「サポートへ連絡」と表示する。
- 移管中: `AvatarOwnershipTransfer.pending` のうち、`request_actor_public_id` がこの主体のペルソナ public_id で、かつ有効期限内のものがあれば阻害とする。
- 別タブとの競合（原仕様 G）: Avatar 移管要求の `AvatarOwnershipTransfers::RequestOperation` も、要求者の Client 行をロックしてから凍結していないことを確認するように変更する。退会確定は同じ Client 行を FOR UPDATE でロックしてからチェックする。DB は別々だが、ロックの順序を揃えることで競合を閉じる。
- 判定に必要な情報を取得できない場合は、通過とみなさず退会確定を止める。

### 画面とルート

- 現在の `Base::App::Identity::WithdrawalsController` と `Withdrawal::SessionsController` は Inertia を使っている（`render inertia:` と `layout "base/app/inertia"`）。ERB 版を作る場合は、新しい layout `standalone_ceremony` と `ceremony-*` クラスを使う（例: `app/views/base/app/identity/session_inventories/`）。
- 旧経路は廃止して、裏口を塞ぐ。対象は Ceremony（`ClientWithdrawalCeremony`、`withdrawal_ceremony_*` concern）と、`edit` / `create` / `destroy`、`/identity/withdrawal/session`。あわせて `AuthenticationWithdrawalGate` の allowlist と `BrowserRpAuthentication#render_browser_rp_withdrawal_required!` の誘導先を見直す。
  - `WithdrawalCeremonyReentry#create` は常に `AccessOpDataUnavailableError` を返している。
- org: `Base::Org::Identity::WithdrawalsController#show` は案内表示だけ。Operator の退会は `OrgOperatorLifecycleExecute`（承認制）が `deactivated_at` を書く。
  - `adr/sign-withdrawal-and-membership-surface-policy.md` は、org のセルフサービス退会を新しい ADR なしに追加することを禁じている。今回の決定で org をどこまで扱うかは、ADR として記録する。

### ホストと設定

- ホストは `lib/config_values_host_family_values.rb`（boot_config）、`config/routes/base.rb` の host constraints、`config/environments/production.rb`、`config/initializers/content_security_policy.rb`、`app/values/fqdn_availability_registry.rb`、`lib/base_sign_response_cache_control.rb`、`.envrc` に分散している。
- exit.umaxica.app と exit.umaxica.org を追加し、開発環境では `exit.app.localhost` / `exit.org.localhost` を使う。`ENV.fetch` は引数 1 つで呼び、デフォルト値を持たせない。

### 既存のテスト

- 退会関連のテストは多数ある（`test/**/withdrawal*`、`withdrawal_gate_invariant_test.rb` など）。現仕様に依存しているものは、意図を確認したうえで更新する。

## 4. 進め方と完了条件

原仕様の第 15〜17 節に従ってください（TDD、受入試験 A〜X、最終報告の項目）。加えて次を守ってください。

- 新しいテーブルや JSON の形状を、承認済みの内容から変える場合は、Before/After を示してオーナーの承認を得る。
- 外部（Access と Visa）の変更が必要な部分は有効化しない。必要な契約と有効化の条件を報告する。
- test helper の新設と `test_helper.rb` の編集は禁止（`generic/testing.mdc`）。
- マイグレーションの後は `bin/rails db:verify_no_schema_drift` を実行し、構造ダンプの差分を確認する。
