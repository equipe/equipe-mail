module EquipeMail
  class Railtie < Rails::Railtie
    initializer 'equipe_mail.resend' do
      Resend.api_key ||= EquipeMail.api_key

      ActiveSupport.on_load(:action_mailer) do
        add_delivery_method :resend_with_retry, EquipeMail::Delivery
      end
    end
  end
end
