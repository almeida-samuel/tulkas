# frozen_string_literal: true

require "test_helper"

class CardsTest < Minitest::Test
  include Todo::TestData

  def setup
    new_store
    @app = Todo::App.new(@store, today: -> { TODAY })
  end

  def request(method, path, as: @ana, **params)
    @app.call(Todo::Request.new(method: method, path: path, params: params, user: as))
  end

  def test_a_request_from_nobody_is_asked_to_sign_in
    response = request("GET", "/cards", as: nil)

    assert_equal 401, response.status
    assert_includes response.body, "Sign in to see your cards."
  end

  def test_the_root_goes_to_the_card_list
    assert_equal [303, "/cards"], request("GET", "/").then { |response| [response.status, response.location] }
  end

  def test_an_unknown_path_is_not_found
    assert_equal 404, request("GET", "/boards").status
  end

  def test_the_list_shows_the_persons_cards_and_not_other_peoples
    new_card(@ana, title: "Renew the passport")
    new_card(@bruno, title: "Pay the rent")
    response = request("GET", "/cards")

    assert_equal 200, response.status
    assert_includes response.body, "Renew the passport"
    refute_includes response.body, "Pay the rent"
    assert_includes response.body, "Signed in as Ana Souza"
  end

  def test_the_list_filters_by_status_and_marks_the_chosen_filter
    new_card(@ana, title: "Open one")
    new_card(@ana, title: "Done one", status: "done")
    response = request("GET", "/cards", status: "done")

    assert_includes response.body, "Done one"
    refute_includes response.body, "Open one"
    assert_includes response.body, '<a href="/cards?status=done" aria-current="page">Done</a>'
  end

  def test_an_unknown_filter_shows_all_cards
    new_card(@ana, title: "Open one")

    assert_includes request("GET", "/cards", status: "archived").body, "Open one"
  end

  def test_each_filter_has_its_own_empty_message
    assert_includes request("GET", "/cards").body, "You have no cards yet."
    assert_includes request("GET", "/cards", status: "open").body, "You have no open cards."
    assert_includes request("GET", "/cards", status: "done").body, "You have no done cards."
  end

  def test_the_list_marks_an_overdue_card
    new_card(@ana, title: "Late", due_on: "2026-03-09")
    new_card(@ana, title: "Today", due_on: "2026-03-10")

    assert_equal 1, request("GET", "/cards").body.scan("Overdue").size
  end

  def test_the_new_card_form_is_shown
    response = request("GET", "/cards/new")

    assert_equal 200, response.status
    assert_includes response.body, '<form method="post" action="/cards">'
  end

  def test_creating_a_card_stores_it_and_goes_to_it
    response = request("POST", "/cards", title: "Buy milk", notes: "Two liters", due_on: "2026-03-31")
    card = @store.cards_for(@ana).first

    assert_equal [303, "/cards/#{card.token}"], [response.status, response.location]
    assert_equal ["Buy milk", "Two liters", Date.new(2026, 3, 31)], [card.title, card.notes, card.due_on]
  end

  def test_creating_an_invalid_card_shows_the_errors_and_what_was_typed
    response = request("POST", "/cards", title: "", due_on: "31/03/2026")

    assert_equal 422, response.status
    assert_includes response.body, "Give the card a title."
    assert_includes response.body, "The due date is not a real date. Use year-month-day."
    assert_includes response.body, 'value="31/03/2026"'
    assert_empty @store.cards
  end

  def test_a_card_page_shows_the_card
    card = new_card(@ana, notes: "Bring two photos.", due_on: "2026-03-31")
    response = request("GET", "/cards/#{card.token}")

    assert_equal 200, response.status
    assert_includes response.body, "Bring two photos."
    assert_includes response.body, "Due on 2026-03-31"
    assert_includes response.body, "Mark as done"
  end

  def test_what_a_person_typed_is_escaped_on_the_page
    card = new_card(@ana, title: "<script>alert(1)</script>")
    body = request("GET", "/cards/#{card.token}").body

    refute_includes body, "<script>"
    assert_includes body, "&lt;script&gt;"
  end

  def test_another_persons_card_and_a_missing_card_are_both_not_found
    card = new_card(@bruno)

    assert_equal 404, request("GET", "/cards/#{card.token}").status
    assert_equal 404, request("GET", "/cards/missing").status
    assert_includes request("GET", "/cards/missing").body, "This card does not exist or is not yours."
  end

  def test_editing_a_card_changes_it
    card = new_card(@ana)
    response = request("POST", "/cards/#{card.token}", title: "Renew the visa", notes: "", due_on: "")

    assert_equal 303, response.status
    assert_equal "Renew the visa", card.title
  end

  def test_an_invalid_edit_changes_nothing_and_shows_what_was_typed
    card = new_card(@ana, due_on: "2026-03-31")
    response = request("POST", "/cards/#{card.token}", title: "", notes: "", due_on: "soon")

    assert_equal 422, response.status
    assert_includes response.body, 'value="soon"'
    assert_equal ["Renew the passport", Date.new(2026, 3, 31)], [card.title, card.due_on]
  end

  def test_another_persons_card_cannot_be_edited
    card = new_card(@bruno)

    assert_equal 404, request("GET", "/cards/#{card.token}/edit").status
    assert_equal 404, request("POST", "/cards/#{card.token}", title: "Mine now").status
    assert_equal "Renew the passport", card.title
  end

  def test_a_card_is_completed_and_reopened
    card = new_card(@ana)
    request("POST", "/cards/#{card.token}/complete")

    assert card.done?
    assert_includes request("GET", "/cards/#{card.token}").body, "Reopen"
    request("POST", "/cards/#{card.token}/reopen")

    assert card.open?
  end

  def test_another_persons_card_cannot_be_completed_or_reopened
    card = new_card(@bruno)

    assert_equal 404, request("POST", "/cards/#{card.token}/complete").status
    assert card.open?
  end

  def test_deleting_asks_for_confirmation_first
    card = new_card(@ana)
    response = request("GET", "/cards/#{card.token}/delete")

    assert_equal 200, response.status
    assert_includes response.body, "&quot;Renew the passport&quot; will be deleted for good. This cannot be undone."
    assert_equal card, @store.find_card(card.token)
  end

  def test_confirming_deletes_the_card_and_goes_to_the_list
    card = new_card(@ana)
    response = request("POST", "/cards/#{card.token}/delete")

    assert_equal [303, "/cards"], [response.status, response.location]
    assert_nil @store.find_card(card.token)
  end

  def test_another_persons_card_shows_no_delete_confirmation
    card = new_card(@bruno)

    assert_equal 404, request("GET", "/cards/#{card.token}/delete").status
  end

  def test_another_persons_card_cannot_be_deleted
    card = new_card(@bruno)

    assert_equal 404, request("POST", "/cards/#{card.token}/delete").status
    assert_equal card, @store.find_card(card.token)
  end
end
