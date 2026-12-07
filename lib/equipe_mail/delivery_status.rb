module EquipeMail
  module DeliveryStatus
    extend ActiveSupport::Concern

    LEVELS = {
      warning: %w[delivery_delayed],
      success: %w[delivered],
      danger: %w[complained bounced failed suppressed]
    }.freeze
    STATUSES = LEVELS.values.flatten.freeze

    def email_sent_as(message_id)
      update_columns(email_message_id: message_id, email_status: nil, email_status_at: nil, email_status_detail: nil)
    end

    def record_email_status(status, at: nil, detail: nil)
      heard_about = email_message_id
      return unless worse_email_status?(status)

      with_lock do
        next unless heard_about == email_message_id && worse_email_status?(status)

        update_columns(email_status: status, email_status_at: at || Time.current, email_status_detail: detail&.truncate(255))
      end
    end

    def email_status_level
      LEVELS.keys.find { LEVELS[it].include?(email_status) }
    end

    private

      def worse_email_status?(status)
        email_status_rank(status) > email_status_rank(email_status)
      end

      def email_status_rank(status)
        LEVELS.values.index { it.include?(status) } || -1
      end
  end
end
