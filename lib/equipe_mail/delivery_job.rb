require 'net/protocol'
require 'action_mailer'

module EquipeMail
  # deliver_later with another try when Resend or the network fails in passing.
  class DeliveryJob < ActionMailer::MailDeliveryJob
    PASSING = [
      Unavailable,
      Resend::Error::RateLimitExceededError,
      Net::OpenTimeout,
      Net::ReadTimeout,
      Errno::ECONNRESET,
      Errno::ECONNREFUSED,
      SocketError
    ].freeze

    retry_on(*PASSING, wait: :polynomially_longer, attempts: 5)
  end
end
