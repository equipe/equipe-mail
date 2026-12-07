module EquipeMail
  # For ApplicationMailer: unreadable addresses are dropped, deliver_later tries again,
  # and `with(tracked_by: record)` gives the record the id its mail went out with.
  module Mailer
    extend ActiveSupport::Concern

    ADDRESS_FIELDS = %i[to cc bcc reply_to].freeze
    OPTIONAL_FIELDS = ADDRESS_FIELDS - %i[to]

    included do
      self.delivery_job = EquipeMail::DeliveryJob

      after_deliver { params&.dig(:tracked_by)&.email_sent_as(message.message_id) }
    end

    def mail(headers = {}, &)
      given = headers.slice(*ADDRESS_FIELDS).compact
      readable = given.transform_values { Addresses.valid(it) }
      dropped = given.values.flat_map { Array.wrap(it) }.join(', ') if readable.values.flatten.size < given.values.flatten.size
      logger&.warn("equipe-mail: kept #{readable.values.flatten.join(', ').presence || 'nothing'} of #{dropped}") if dropped

      super(headers.except(*OPTIONAL_FIELDS).merge(readable.reject { |field, addresses| OPTIONAL_FIELDS.include?(field) && addresses.empty? }), &)
    end
  end
end
