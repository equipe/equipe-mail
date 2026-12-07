module EquipeMail
  module WebhooksController
    extend ActiveSupport::Concern

    included do
      skip_forgery_protection
      before_action :verify_webhook
      rescue_from(Webhook::InvalidSignature) { head :unauthorized }
    end

    def create
      event = Webhook::Event.parse(request.raw_post)
      delivery = email_delivery(event.message_id) if event.delivery?
      delivery&.record_email_status(event.status, at: event.at, detail: event.detail)

      head :ok
    end

    private

      def verify_webhook
        Webhook.verify!(request.raw_post, request.headers)
      end
  end
end
