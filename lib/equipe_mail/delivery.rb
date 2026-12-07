module EquipeMail
  class Delivery < Resend::Mailer
    ATTEMPTS = 6
    LONGEST_WAIT = 10
    STILL_SENDING = 'concurrent_idempotent_requests'.freeze
    USED_UP = %w[daily_quota_exceeded monthly_quota_exceeded].freeze

    def self.with_idempotency_key(key)
      ActiveSupport::IsolatedExecutionState[:equipe_mail_idempotency_key] = key
      yield
    ensure
      ActiveSupport::IsolatedExecutionState[:equipe_mail_idempotency_key] = nil
    end

    def deliver!(mail)
      key = ActiveSupport::IsolatedExecutionState[:equipe_mail_idempotency_key]
      mail[:options] = { idempotency_key: key } if key && mail[:options].blank?
      attempts = 0
      begin
        super
      rescue Resend::Error::RateLimitExceededError => e
        raise if USED_UP.include?(e.name)
        raise unavailable(e) if (attempts += 1) == ATTEMPTS || e.retry_after.to_i > LONGEST_WAIT

        sleep [ e.retry_after.to_i, 1 ].max + rand
        retry
      rescue Resend::Error::ServerError => e
        raise(fault_of_resend?(e) ? unavailable(e) : e)
      rescue Resend::Error::ClientError => e
        raise(e.name == STILL_SENDING ? unavailable(e) : e)
      end
    ensure
      @resend_params = nil
    end

    def build_resend_params(mail)
      @resend_params ||= super
    end

    def get_attachments(mail)
      mail.attachments.map do |part|
        { filename: part.filename, content: Base64.strict_encode64(part.body.decoded) }.tap do |attachment|
          attachment[:content_id] = part.cid if part.inline?
        end
      end
    end

    private

      def fault_of_resend?(error)
        error.is_a?(Resend::Error::InternalServerError) || error.code.to_i >= 500
      end

      def unavailable(error)
        Unavailable.new(error.message, error.code, error.headers, name: error.name)
      end
  end
end
