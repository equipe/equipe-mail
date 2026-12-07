require 'json'
require 'openssl'
require 'base64'

module EquipeMail
  module Webhook
    class MissingSecret < StandardError; end
    class InvalidSignature < StandardError; end

    HEADERS = %w[svix-id svix-timestamp svix-signature].freeze

    Event = Data.define(:status, :message_id, :at, :detail) do
      def self.parse(payload)
        event = JSON.parse(payload)
        data = event['data'].is_a?(Hash) ? event['data'] : {}
        reason = data.dig('bounce', 'message') || data.dig('failed', 'reason') || data.dig('suppressed', 'message')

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

    def self.verify!(payload, headers, secret: EquipeMail.webhook_secret)
      raise MissingSecret, 'resend.webhook_secret is not set' if secret.blank?

      Resend::Webhooks.verify(payload: payload, webhook_secret: secret, headers: HEADERS.to_h { [ it.underscore.to_sym, headers[it] ] })
    rescue RuntimeError => e
      raise MissingSecret, 'resend.webhook_secret cannot be decoded' if e.message.start_with?('Failed to decode webhook secret')

      raise InvalidSignature, e.message
    end

    # The headers Resend would send with the payload, for an app's tests.
    def self.sign(payload, secret:, id: 'msg_test', timestamp: Time.now.to_i)
      signature = Base64.strict_encode64(OpenSSL::HMAC.digest('sha256', Base64.strict_decode64(secret.delete_prefix('whsec_')), "#{id}.#{timestamp}.#{payload}"))

      { 'svix-id' => id, 'svix-timestamp' => timestamp.to_s, 'svix-signature' => "v1,#{signature}" }
    end
  end
end
