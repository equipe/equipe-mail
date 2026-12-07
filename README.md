# equipe-mail

How Equipe's Rails apps send mail through [Resend](https://resend.com) and follow what became of it. One place for what was a copy in every app: the delivery method, the rule for what an address is, the delivery job, the delivery status and the webhook Resend reports to.

Each app keeps what is its own: the sender address, who an answer should reach, its API key, and where a status is stored and shown.

## Install

```ruby
gem 'equipe-mail', github: 'equipe/equipe-mail', branch: 'master'
```

Credentials, one key per app:

```yaml
resend:
  api_key: re_...
  webhook_secret: whsec_...   # only when the app follows delivery
```

`bin/set-credential` in equipe-infrastructure writes them without showing them.

## Send

```ruby
# config/environments/production.rb
config.action_mailer.delivery_method = :resend_with_retry
```

```ruby
class ApplicationMailer < ActionMailer::Base
  include EquipeMail::Mailer

  default from: 'app@notify.equipe.com'
end
```

- **Rate limit.** Resend's limit of requests a second is shared by every app of the team. A refused mail waits as long as Resend says and is sent again, six times at most. When that is not enough, or the wait is longer than ten seconds, it raises `EquipeMail::Unavailable`. When the day's or month's quota is used up it fails at once with Resend's own error.
- **Addresses.** Resend refuses the whole mail for one address it cannot read. `to`, `cc`, `bcc` and `reply_to` keep only what `EquipeMail::Addresses.valid` reads: `a@b.se`, `Name <a@b.se>`, and several in one text by comma, semicolon or line. What is left out is logged. An address needs a dot in its domain, and one with å, ä or ö is not read yet.
- **Reply-to.** A reply-to without a readable address is left out, so the app's default stands, or the answer goes to the sender.
- **deliver_later** runs `EquipeMail::DeliveryJob`, which tries five times on `EquipeMail::Unavailable` (Resend answers 5xx, or stays over its rate limit) and when the network fails. A mail Resend refuses for what it holds (4xx), or for a quota that is used up, fails at once. Every attempt of a job sends its job id as idempotency key, so a mail Resend took before the answer was lost is not sent twice. Resend remembers a key for 24 hours and refuses the same key with another content (409), so a mail must come out the same at every attempt.
- **Attachments** go as base64.

In an app's tests, use `assert_enqueued_emails` rather than naming the job class: an assertion that no `ActionMailer::MailDeliveryJob` was enqueued passes without checking anything.

A mail with no readable recipient is still handed to Resend, which refuses it, so the failure is seen. Check with `EquipeMail::Addresses.valid(addresses).any?` first where that should not happen.

## Follow delivery

A record that should show what became of its mail has four columns:

```ruby
add_column :invoices, :email_message_id, :string
add_column :invoices, :email_status, :string
add_column :invoices, :email_status_at, :datetime
add_column :invoices, :email_status_detail, :string
add_index :invoices, :email_message_id, where: 'email_message_id IS NOT NULL', algorithm: :concurrently
```

```ruby
class Invoice < ApplicationRecord
  include EquipeMail::DeliveryStatus
end

InvoiceMailer.with(tracked_by: invoice).mailings(invoice).deliver_now
```

`tracked_by` gives the record the id its mail went out with and clears the status of its last mail. It works with `deliver_later` too. A record that is made after the mail is sent takes the id itself: `Invoice.create!(email_message_id: mail.message_id)`.

 The webhook then fills in `email_status` (`delivered`, `delivery_delayed`, `bounced`, `complained`, `failed`, `suppressed`), when, and for a failure whom and why. `email_status_level` is `:success`, `:warning` or `:danger` for the label.

A mail has an event per recipient in no certain order, so the worst is kept, and the first failure with its reason. The status is written with `update_columns`: no validations, callbacks or history.

```ruby
# config/routes.rb
namespace :api do
  namespace :resend do
    resources :webhooks, only: :create
  end
end
```

```ruby
class Api::Resend::WebhooksController < ApplicationController
  include EquipeMail::WebhooksController
  allow_unauthenticated_access

  private

    def email_delivery(message_id)
      Invoice.find_by(email_message_id: message_id)
    end
end
```

In Resend, add the webhook with the events delivered, delivery_delayed, bounced, complained, failed and suppressed. Resend sends every app's events to every webhook of the team, so an id the app does not know is answered 200 and left. A payload not signed with the secret gets 401. A secret that is missing or cannot be decoded raises `EquipeMail::Webhook::UnusableSecret`, so it shows in equipe-monitor rather than as silent 401s.

In an app's tests, set `EquipeMail.webhook_secret` and let `EquipeMail::Webhook.sign(payload, secret:)` give the headers Resend would send.

## Develop

```
bundle install
bundle exec rake
bundle exec rubocop
```
