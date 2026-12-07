require 'test_helper'

class AddressesTest < ActiveSupport::TestCase
  test 'keeps addresses as they are, one or many' do
    assert_equal [ 'a@example.com' ], valid('a@example.com')
    assert_equal [ 'a@example.com', 'b@example.com' ], valid([ 'a@example.com', 'b@example.com' ])
  end

  test 'reads several addresses in one text, by comma, semicolon or line' do
    assert_equal [ 'a@example.com', 'b@example.com', 'c@example.com', 'd@example.com' ], valid("a@example.com, b@example.com; c@example.com\nd@example.com")
  end

  test 'takes the address out of one written with a name' do
    assert_equal [ 'kelly@example.com' ], valid('Kelly Rider <kelly@example.com>')
    assert_equal [ 'kelly@example.com', 'mum@example.com' ], valid('"Rider, Kelly" <kelly@example.com>, Mum <mum@example.com>')
    assert_equal [ 'kelly@example.com' ], valid(' kelly @example.com ')
  end

  test 'drops what resend cannot read, and keeps the rest' do
    assert_equal [ 'office@club.example' ], valid('office@club.example; www.club.example')
    assert_equal [ 'office@club.example' ], valid([ 'call the office', 'office@club.example', nil, '' ])
    assert_empty valid('office@club')
    assert_empty valid('office@club.example.')
    assert_empty valid(nil)
  end

  test 'says what it could not read' do
    assert_equal [ 'call', 'me', 'office@club' ], EquipeMail::Addresses.unreadable([ 'kelly@example.com; call me', 'office@club', nil, '' ])
    assert_empty EquipeMail::Addresses.unreadable('Kelly <kelly@example.com>')
  end

  test 'an address is given once' do
    assert_equal [ 'a@example.com' ], valid('a@example.com, a@example.com')
  end

  private

    def valid(addresses) = EquipeMail::Addresses.valid(addresses)
end
