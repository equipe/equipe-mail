module EquipeMail
  # Resend's limit of requests a second is shared by every app of the team, so a refused mail waits as long as Resend says.
  class Delivery < Resend::Mailer
    ATTEMPTS = 6
    LONGEST_WAIT = 10
    USED_UP = %w[daily_quota_exceeded monthly_quota_exceeded].freeze

    def deliver!(mail)
      attempts = 0
      begin
        super
      rescue Resend::Error::RateLimitExceededError => e
        raise if (attempts += 1) == ATTEMPTS || e.retry_after.to_i > LONGEST_WAIT || USED_UP.include?(e.name)

        sleep [ e.retry_after.to_i, 1 ].max + rand
        retry
      rescue Resend::Error::ServerError => e
        raise unless e.instance_of?(Resend::Error::ServerError) || e.is_a?(Resend::Error::InternalServerError)

        raise Unavailable.new(e.message, e.code, e.headers, name: e.name)
      end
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
  end
end
