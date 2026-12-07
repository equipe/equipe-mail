require 'test_helper'

class MailerTest < ActionMailer::TestCase
  include ActiveJob::TestHelper

  test 'what is not an address is dropped from to, cc and bcc' do
    mail = ApplicationMailer.invoice(to: 'kelly@example.com; call me', cc: [ 'mum@example.com', 'mum' ], bcc: 'www.example.com')

    assert_equal [ 'kelly@example.com' ], mail.to
    assert_equal [ 'mum@example.com' ], mail.cc
    assert_nil mail.bcc
  end

  test 'an answer goes to the sender when the reply-to holds no address, and to the one it names otherwise' do
    assert_nil ApplicationMailer.invoice(to: 'kelly@example.com', reply_to: 'call the office').reply_to
    assert_nil ApplicationMailer.invoice(to: 'kelly@example.com', reply_to: nil).reply_to
    assert_equal [ 'office@club.example' ], ApplicationMailer.invoice(to: 'kelly@example.com', reply_to: 'Office <office@club.example>').reply_to
  end

  test "an app's default reply-to stands when a mail's own holds no address" do
    mailer = Class.new(ApplicationMailer) { default reply_to: 'support@equipe.com' }

    assert_equal [ 'support@equipe.com' ], mailer.invoice(to: 'kelly@example.com', reply_to: 'call the office').reply_to
    assert_equal [ 'office@club.example' ], mailer.invoice(to: 'kelly@example.com', reply_to: 'office@club.example').reply_to
  end

  test 'the record a mail is tracked by gets the id the mail went out with, and loses the status of its last mail' do
    invoice = Invoice.create!(email_message_id: 'old', email_status: 'bounced', email_status_at: Time.current, email_status_detail: 'gone')

    mail = ApplicationMailer.with(tracked_by: invoice).invoice(to: 'kelly@example.com').deliver_now

    assert_equal [ mail.message_id, nil, nil, nil ], invoice.reload.values_at(:email_message_id, :email_status, :email_status_at, :email_status_detail)
  end

  test 'deliver_later tries again when resend is unavailable or over its rate limit, not when it refuses the mail' do
    assert_enqueued_with(job: EquipeMail::DeliveryJob) { ApplicationMailer.invoice(to: 'kelly@example.com').deliver_later }

    [ EquipeMail::Unavailable.new('Oops', 500), Net::ReadTimeout.new ].each do |fault|
      stub_singleton_method(ApplicationMailer, :deliver_mail) { |*| raise fault }
      perform_enqueued_jobs(only: EquipeMail::DeliveryJob)
      assert_enqueued_jobs 1, only: EquipeMail::DeliveryJob
      restore_stubs
    end

    stub_singleton_method(ApplicationMailer, :deliver_mail) { |*| raise Resend::Error::InvalidRequestError.new('No', 422) }
    assert_raises(Resend::Error::InvalidRequestError) { perform_enqueued_jobs(only: EquipeMail::DeliveryJob) }
    assert_no_enqueued_jobs
  end
end
