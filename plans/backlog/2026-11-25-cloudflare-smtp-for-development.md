# Cloudflare SMTP for Cockpit development

Status: Backlog follow-up recorded on 2026-11-25. Cockpit implementation remains open.

Switch real email delivery in Cockpit's Rails development environment from Amazon SES to Cloudflare
Email Sending over SMTP. Keep automated tests on Action Mailer `:test` with no external delivery,
and keep production on Amazon SES SMTP.

Configure Cockpit's development sender and SMTP credentials in local ignored configuration. Verify a
real development email reaches a Cloudflare-verified test recipient. Cloudflare Free is for verified
test recipients, not for arbitrary public recipients. Do not change production settings or migrate
inbound mail routing for this work.
