module EquipeMail
  class Railtie < Rails::Railtie
    initializer 'equipe_mail.resend' do |app|
      Resend.api_key ||= app.credentials.dig(:resend, :api_key)
      EquipeMail.webhook_secret ||= app.credentials.dig(:resend, :webhook_secret)

      ActiveSupport.on_load(:action_mailer) do
        add_delivery_method :resend_with_retry, EquipeMail::Delivery
      end
    end
  end
end
