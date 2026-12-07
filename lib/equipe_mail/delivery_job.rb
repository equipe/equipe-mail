require 'net/protocol'
require 'action_mailer'

module EquipeMail
  class DeliveryJob < ActionMailer::MailDeliveryJob
    PASSING = [ Unavailable, Net::OpenTimeout, Net::ReadTimeout, Errno::ECONNRESET, Errno::ECONNREFUSED, SocketError ].freeze

    retry_on(*PASSING, wait: :polynomially_longer, attempts: 5)

    around_perform { |job, block| Delivery.with_idempotency_key(job.job_id, &block) }
  end
end
