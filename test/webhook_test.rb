require 'test_helper'

class WebhookTest < ActionDispatch::IntegrationTest
  setup { @invoice = Invoice.create!(email_message_id: 'abc') }

  test 'a delivered mail is marked on the record with its id' do
    deliver event('email.delivered', created_at: '2026-12-07T10:00:00Z')

    assert_response :ok
    assert_equal [ 'delivered', Time.utc(2026, 12, 7, 10) ], @invoice.reload.values_at(:email_status, :email_status_at)
  end

  test 'a bounce, a failure and a suppression come with whom and why' do
    { 'email.bounced' => { bounce: { message: 'The domain does not exist' } }, 'email.failed' => { failed: { reason: 'The domain does not exist' } },
      'email.suppressed' => { suppressed: { message: 'The domain does not exist' } } }.each do |type, reason|
        @invoice.email_sent_as('abc')

        deliver event(type, to: [ 'kelly@exampel.com' ], **reason)

        assert_equal [ type.delete_prefix('email.'), 'kelly@exampel.com: The domain does not exist' ], @invoice.reload.values_at(:email_status, :email_status_detail)
      end
  end

  test "another app's mail, a mail without an id and an event that is not about delivery are answered and left" do
    deliver event('email.bounced', email_id: 'of another app')
    deliver event('email.bounced', email_id: nil)
    deliver event('email.sent')
    deliver({ type: 'contact.created', data: 'x' }.to_json)
    deliver [ 'not an event' ].to_json

    assert_response :ok
    assert_nil @invoice.reload.email_status
  end

  test 'a failure whose reason is not in the shape we know is marked without a reason' do
    deliver event('email.bounced', bounce: 'gone')

    assert_response :ok
    assert_equal [ 'bounced', nil ], @invoice.reload.values_at(:email_status, :email_status_detail)
  end

  test 'a payload that is not signed with the secret is refused' do
    payload = event('email.bounced')

    post webhooks_path, params: payload, headers: EquipeMail::Webhook.sign(payload, secret: "whsec_#{Base64.strict_encode64('of someone else')}")
    assert_response :unauthorized

    post webhooks_path, params: payload, headers: EquipeMail::Webhook.sign(payload, secret: EquipeMail.webhook_secret, timestamp: 10.minutes.ago.to_i)
    assert_response :unauthorized

    post webhooks_path, params: payload
    assert_response :unauthorized

    assert_nil @invoice.reload.email_status
  end

  test 'a secret that is missing or cannot be read is an error of ours, raised so it is seen' do
    payload = event('email.bounced')
    secret = EquipeMail.webhook_secret

    [ nil, 'whsec_not base64' ].each do |broken|
      EquipeMail.webhook_secret = broken

      assert_raises(EquipeMail::Webhook::UnusableSecret) { post webhooks_path, params: payload, headers: EquipeMail::Webhook.sign(payload, secret: secret) }
    end
  ensure
    EquipeMail.webhook_secret = secret
  end

  private

    def event(type, email_id: 'abc', created_at: Time.current.iso8601, **data)
      { type: type, created_at: created_at, data: { email_id: email_id, to: [ 'kelly@example.com' ], **data } }.to_json
    end

    def deliver(payload)
      post webhooks_path, params: payload, headers: EquipeMail::Webhook.sign(payload, secret: EquipeMail.webhook_secret).merge('CONTENT_TYPE' => 'application/json')
    end
end
