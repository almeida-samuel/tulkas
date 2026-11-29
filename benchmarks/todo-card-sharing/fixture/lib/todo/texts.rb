# frozen_string_literal: true

module Todo
  # Every sentence a person can read lives here, never in a view or in the app.
  module Texts
    ALL = {
      product_name: "Cardlist",
      signed_in_as: "Signed in as %<name>s",
      sign_in_title: "Sign in",
      sign_in_required: "Sign in to see your cards.",
      not_found_title: "Card not found",
      not_found: "This card does not exist or is not yours.",
      cards_title: "Your cards",
      filter_label: "Show",
      filter_all: "All",
      filter_open: "Open",
      filter_done: "Done",
      empty_all: "You have no cards yet.",
      empty_open: "You have no open cards.",
      empty_done: "You have no done cards.",
      new_card: "New card",
      edit_card: "Edit card",
      field_title: "Title",
      field_notes: "Notes",
      field_due_on: "Due on",
      due_on_hint: "Year-month-day, for example 2026-03-31. Leave empty for no due date.",
      save: "Save",
      cancel: "Cancel",
      back_to_cards: "Back to your cards",
      status_open: "Open",
      status_done: "Done",
      overdue: "Overdue",
      due_on: "Due on %<date>s",
      no_due_date: "No due date",
      complete: "Mark as done",
      reopen: "Reopen",
      edit: "Edit",
      delete: "Delete",
      delete_title: "Delete this card?",
      delete_warning: "\"%<title>s\" will be deleted for good. This cannot be undone.",
      delete_confirm: "Delete card",
      error_title_blank: "Give the card a title.",
      error_title_too_long: "The title can have at most 120 characters.",
      error_notes_too_long: "The notes can have at most 2000 characters.",
      error_due_on_invalid: "The due date is not a real date. Use year-month-day."
    }.freeze

    def self.t(key, **values)
      text = ALL.fetch(key)
      values.empty? ? text : format(text, **values)
    end
  end
end
