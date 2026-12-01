# frozen_string_literal: true

require "test_helper"
require "tmpdir"

class StoreTest < Minitest::Test
  include Todo::TestData

  def setup
    new_store
  end

  def test_users_get_increasing_ids
    assert_equal [1, 2], [@ana.id, @bruno.id]
  end

  def test_an_invalid_user_is_refused
    assert_raises(Todo::Invalid) { @store.add_user(name: "", email: "x@example.com") }
  end

  def test_an_email_already_in_use_is_refused_whatever_its_case
    assert_raises(Todo::Invalid) { @store.add_user(name: "Other Ana", email: "ANA@example.com") }
  end

  def test_a_user_is_found_by_email_whatever_its_case
    assert_equal @ana, @store.find_user_by_email(" Ana@Example.com ")
    assert_nil @store.find_user_by_email("nobody@example.com")
  end

  def test_an_invalid_card_is_refused
    assert_raises(Todo::Invalid) { new_card(@ana, title: "") }
  end

  def test_a_card_for_a_missing_owner_is_refused
    assert_raises(Todo::Invalid) { @store.add_card(Todo::Card.new(owner_id: 99, title: "Orphan")) }
  end

  def test_a_card_is_found_by_its_token
    card = new_card(@ana)

    assert_equal card, @store.find_card(card.token)
    assert_nil @store.find_card("missing")
  end

  def test_a_person_sees_only_their_own_cards
    mine = new_card(@ana)
    new_card(@bruno, title: "Pay the rent")

    assert_equal [mine], @store.cards_for(@ana)
  end

  def test_cards_are_filtered_by_status_and_an_unknown_status_shows_all
    open = new_card(@ana, title: "Open one")
    done = new_card(@ana, title: "Done one", status: "done")

    assert_equal [open], @store.cards_for(@ana, status: "open")
    assert_equal [done], @store.cards_for(@ana, status: "done")
    assert_equal [open, done], @store.cards_for(@ana, status: "archived")
  end

  def test_cards_are_ordered_open_first_then_by_due_date_then_by_creation
    done = new_card(@ana, title: "Done", status: "done", due_on: "2026-01-01")
    undated = new_card(@ana, title: "Undated")
    later = new_card(@ana, title: "Later", due_on: "2026-04-01")
    sooner = new_card(@ana, title: "Sooner", due_on: "2026-03-01")
    undated_too = new_card(@ana, title: "Undated too")

    assert_equal [sooner, later, undated, undated_too, done], @store.cards_for(@ana)
  end

  def test_a_deleted_card_is_gone
    card = new_card(@ana)
    @store.delete_card(card)

    assert_nil @store.find_card(card.token)
  end

  def test_the_store_survives_a_round_trip_through_a_file
    card = new_card(@ana, due_on: "2026-03-31")
    Dir.mktmpdir do |directory|
      path = File.join(directory, "store.json")
      @store.save(path)
      loaded = Todo::Store.load(path)

      assert_equal %w[ana@example.com bruno@example.com], loaded.users.map(&:email)
      assert_equal card.to_h, loaded.find_card(card.token).to_h
    end
  end
end
