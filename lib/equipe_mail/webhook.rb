require 'json'
require 'openssl'
require 'base64'

module EquipeMail
  module Webhook
    class UnusableSecret < StandardError; end
    class InvalidSignature < StandardError; end

    HEADERS = %w[svix-id svix-timestamp svix-signature].freeze
    REASONS = { 'bounce' => 'message', 'failed' => 'reason', 'suppressed' => 'message' }.freeze

    Event = Data.define(:status, :message_id, :at, :detail) do
      def self.parse(payload)
        event = JSON.parse(payload)
        event = {} unless event.is_a?(Hash)
        data = event['data'].is_a?(Hash) ? event['data'] : {}
        reason = REASONS.filter_map { |part, key| data[part][key] if data[part].is_a?(Hash) }.first

        new(
          status: event['type'].to_s.delete_prefix('email.'),
          message_id: data['email_id'].presence,
          at: event['created_at'],
          detail: ("#{Array(data['to']).join(', ')}: #{reason}" if reason)
        )
      end

      def delivery?
        message_id && DeliveryStatus::STATUSES.include?(status)
      end
    end

    def self.verify!(payload, headers)
      raise UnusableSecret, 'resend.webhook_secret is not set' if EquipeMail.webhook_secret.blank?

      Resend::Webhooks.verify(payload: payload, webhook_secret: EquipeMail.webhook_secret, headers: HEADERS.to_h { [ it.underscore.to_sym, headers[it] ] })
    rescue RuntimeError => e
      raise UnusableSecret, 'resend.webhook_secret cannot be decoded' if e.message.start_with?('Failed to decode webhook secret')

      raise InvalidSignature, e.message
    end

    # The headers Resend would send with the payload, for an app's tests.
    def self.sign(payload, secret:, id: 'msg_test', timestamp: Time.now.to_i)
      signature = Base64.strict_encode64(OpenSSL::HMAC.digest('sha256', Base64.strict_decode64(secret.delete_prefix('whsec_')), "#{id}.#{timestamp}.#{payload}"))

      { 'svix-id' => id, 'svix-timestamp' => timestamp.to_s, 'svix-signature' => "v1,#{signature}" }
    end
  end
end
