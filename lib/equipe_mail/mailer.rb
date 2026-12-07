module EquipeMail
  module Mailer
    extend ActiveSupport::Concern

    ADDRESS_FIELDS = %i[to cc bcc reply_to].flat_map { [ it, it.to_s ] }.freeze

    included do
      self.delivery_job = EquipeMail::DeliveryJob

      after_deliver { params&.dig(:tracked_by)&.email_sent_as(message.message_id) }
    end

    def mail(headers = {}, &)
      given = headers.slice(*ADDRESS_FIELDS)
      unreadable = given.values.flat_map { Addresses.unreadable(it) }
      logger&.warn("equipe-mail: left out #{unreadable.join(', ')}") if unreadable.any?

      super(headers.except(*ADDRESS_FIELDS).merge(given.transform_values { Addresses.valid(it) }.compact_blank), &)
    end
  end
end
