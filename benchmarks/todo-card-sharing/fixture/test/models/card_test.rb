# frozen_string_literal: true

require "test_helper"

class CardTest < Minitest::Test
  TODAY = Date.new(2026, 3, 10)

  def card(**attributes)
    Todo::Card.new(owner_id: 1, title: "Renew the passport", **attributes)
  end

  def test_a_card_with_a_title_is_valid_and_open
    assert card.valid?
    assert card.open?
  end

  def test_a_new_card_gets_a_sixteen_character_token
    assert_match(/\A[A-Za-z0-9]{16}\z/, card.token)
    refute_equal card.token, card.token
  end

  def test_a_blank_title_is_invalid
    assert_equal [:error_title_blank], card(title: "   ").errors
  end

  def test_a_title_of_120_characters_is_valid_and_121_is_not
    assert card(title: "a" * 120).valid?
    assert_equal [:error_title_too_long], card(title: "a" * 121).errors
  end

  def test_notes_of_2000_characters_are_valid_and_2001_are_not
    assert card(notes: "a" * 2000).valid?
    assert_equal [:error_notes_too_long], card(notes: "a" * 2001).errors
  end

  def test_the_title_and_notes_are_trimmed
    trimmed = card(title: "  Pay rent ", notes: " by transfer ")

    assert_equal ["Pay rent", "by transfer"], [trimmed.title, trimmed.notes]
  end

  def test_an_empty_due_date_means_no_due_date
    assert_nil card(due_on: "").due_on
    assert_nil card(due_on: nil).due_on
  end

  def test_a_due_date_is_read_from_year_month_day
    assert_equal Date.new(2026, 3, 31), card(due_on: "2026-03-31").due_on
  end

  def test_a_due_date_that_is_not_a_real_date_is_invalid_and_kept_as_typed
    [" 31/03/2026", "2026-02-30", "soon", "2026-3-1"].each do |typed|
      invalid = card(due_on: typed)

      assert_equal [:error_due_on_invalid], invalid.errors, typed
      assert_equal typed.strip, invalid.due_on_input
    end
  end

  def test_completing_and_reopening_change_the_status
    changed = card
    changed.complete!

    assert changed.done?
    changed.reopen!

    assert changed.open?
  end

  def test_an_unknown_status_falls_back_to_open
    assert card(status: "archived").open?
  end

  def test_an_open_card_is_overdue_only_after_its_due_day
    refute card(due_on: "2026-03-10").overdue?(TODAY)
    assert card(due_on: "2026-03-09").overdue?(TODAY)
  end

  def test_a_done_card_and_a_card_with_no_due_date_are_never_overdue
    refute card(due_on: "2026-03-09", status: "done").overdue?(TODAY)
    refute card.overdue?(TODAY)
  end

  def test_a_card_is_owned_only_by_its_owner
    assert card.owned_by?(Todo::User.new(id: 1, name: "Ana", email: "ana@example.com"))
    refute card.owned_by?(Todo::User.new(id: 2, name: "Bruno", email: "bruno@example.com"))
    refute card.owned_by?(nil)
  end

  def test_a_card_survives_a_round_trip_through_a_hash
    original = card(notes: "Two photos", due_on: "2026-03-31", status: "done")
    copy = Todo::Card.from_h(original.to_h)

    assert_equal original.to_h, copy.to_h
  end
end
