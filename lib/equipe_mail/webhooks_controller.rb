module EquipeMail
  # For the controller Resend posts to. The app says which record a mail's id belongs to:
  #
  #   def email_delivery(message_id) = Invoice.find_by(email_message_id: message_id)
  module WebhooksController
    extend ActiveSupport::Concern

    included do
      skip_forgery_protection
      before_action :verify_webhook
      rescue_from(Webhook::InvalidSignature) { head :unauthorized }
    end

    def create
      event = Webhook::Event.parse(request.raw_post)
      email_delivery(event.message_id)&.record_email_status(event.status, at: event.at, detail: event.detail) if event.delivery?

      head :ok
    end

    private

      def verify_webhook
        Webhook.verify!(request.raw_post, request.headers)
      end
  end
end
