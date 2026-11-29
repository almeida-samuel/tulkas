# frozen_string_literal: true

require "test_helper"

class UserTest < Minitest::Test
  def test_a_user_with_a_name_and_an_email_is_valid
    assert Todo::User.new(id: 1, name: "Ana", email: "ana@example.com").valid?
  end

  def test_a_blank_name_is_invalid
    assert_includes Todo::User.new(id: 1, name: "  ", email: "ana@example.com").errors, :name_blank
  end

  def test_an_email_without_an_at_sign_is_invalid
    assert_includes Todo::User.new(id: 1, name: "Ana", email: "ana.example.com").errors, :email_invalid
  end

  def test_the_email_is_trimmed_and_lowercased
    assert_equal "ana@example.com", Todo::User.new(id: 1, name: "Ana", email: "  Ana@Example.COM ").email
  end

  def test_a_user_survives_a_round_trip_through_a_hash
    user = Todo::User.from_h(Todo::User.new(id: 7, name: "Ana", email: "ana@example.com").to_h)

    assert_equal [7, "Ana", "ana@example.com"], [user.id, user.name, user.email]
  end
end
