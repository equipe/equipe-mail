require 'test_helper'

class DeliveryStatusTest < ActiveSupport::TestCase
  setup { @invoice = Invoice.create!(email_message_id: 'abc') }

  test 'the worst of what is heard about a mail is kept, in whatever order it comes' do
    [ %w[delivered delivered], %w[delivery_delayed delivered], %w[bounced bounced], %w[delivered bounced] ].each do |heard, kept|
      @invoice.record_email_status(heard)

      assert_equal kept, @invoice.reload.email_status
    end
  end

  test 'the first failure stays with its time and reason when another follows' do
    @invoice.record_email_status('bounced', at: '2026-12-07T10:00:00Z', detail: 'kelly@exampel.com: The domain does not exist')
    @invoice.record_email_status('complained', at: '2026-12-07T11:00:00Z')

    assert_equal [ 'bounced', 'kelly@exampel.com: The domain does not exist', Time.utc(2026, 12, 7, 10) ], @invoice.reload.values_at(:email_status, :email_status_detail, :email_status_at)
  end

  test 'what is not a delivery status changes nothing, and a status without a time gets now' do
    @invoice.record_email_status('opened')
    assert_nil @invoice.reload.email_status

    @invoice.record_email_status('delivered')
    assert_in_delta Time.current, @invoice.reload.email_status_at, 5
  end

  test 'a long reason is cut to what the column holds' do
    @invoice.record_email_status('failed', detail: 'x' * 300)

    assert_equal 255, @invoice.reload.email_status_detail.length
  end

  test 'a record read before a worse status was saved does not write over it' do
    stale = Invoice.find(@invoice.id)
    @invoice.record_email_status('bounced')

    stale.record_email_status('delivered')

    assert_equal 'bounced', @invoice.reload.email_status
  end

  test 'word about an earlier mail is left out once the record has sent a new one' do
    stale = Invoice.find(@invoice.id)
    @invoice.email_sent_as('reminder')

    stale.record_email_status('bounced')

    assert_nil @invoice.reload.email_status
  end

  test 'the level says how a status should look' do
    assert_nil @invoice.email_status_level
    assert_equal(%i[warning success danger danger danger danger], %w[delivery_delayed delivered bounced complained failed suppressed].map { Invoice.new(email_status: it).email_status_level })
  end
end
