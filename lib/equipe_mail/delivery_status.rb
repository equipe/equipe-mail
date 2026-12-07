module EquipeMail
  # For a record with email_message_id, email_status, email_status_at and email_status_detail.
  module DeliveryStatus
    extend ActiveSupport::Concern

    # A mail has an event per recipient, in no certain order: the worst of them is what needs to be seen.
    LEVELS = {
      warning: %w[delivery_delayed],
      success: %w[delivered],
      danger: %w[complained bounced failed suppressed]
    }.freeze
    STATUSES = LEVELS.values.flatten.freeze

    def email_sent_as(message_id)
      update_columns(email_message_id: message_id, email_status: nil, email_status_at: nil, email_status_detail: nil)
    end

    def record_email_status(status, at: nil, detail: nil, of: email_message_id)
      with_lock do
        next if of != email_message_id || email_status_rank(status) <= email_status_rank(email_status)

        update_columns(email_status: status, email_status_at: at || Time.current, email_status_detail: detail&.truncate(255))
      end
    end

    def email_status_level
      LEVELS.keys.find { LEVELS[it].include?(email_status) }
    end

    private

      def email_status_rank(status)
        LEVELS.values.index { it.include?(status) } || -1
      end
  end
end
