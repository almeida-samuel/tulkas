# frozen_string_literal: true

module Todo
  Request = Struct.new(:method, :path, :params, :user) do
    def initialize(method:, path:, params: {}, user: nil)
      super(method.to_s.upcase, path.to_s, params.to_h.transform_keys(&:to_s), user)
    end
  end

  Response = Struct.new(:status, :body, :location)

  # Turns one request into one response. The request already carries the
  # signed-in person (or nil); nothing here reads or writes outside the store.
  class App
    FILTERS = %w[all open done].freeze

    def initialize(store, today: -> { Date.today })
      @store = store
      @today = today
    end

    def call(request)
      return sign_in_required unless request.user

      route(request)
    end

    private

    def route(request)
      case [request.method, *request.path.split("/").reject(&:empty?)]
      in ["GET"] then redirect("/cards")
      in ["GET", "cards"] then index(request)
      in ["GET", "cards", "new"] then new_card(request)
      in ["POST", "cards"] then create(request)
      in ["GET", "cards", token] then show(request, token)
      in ["GET", "cards", token, "edit"] then edit(request, token)
      in ["POST", "cards", token] then update(request, token)
      in ["POST", "cards", token, "complete"] then change_status(request, token, :complete!)
      in ["POST", "cards", token, "reopen"] then change_status(request, token, :reopen!)
      in ["GET", "cards", token, "delete"] then confirm_delete(request, token)
      in ["POST", "cards", token, "delete"] then delete(request, token)
      else not_found(request)
      end
    end

    def index(request)
      filter = FILTERS.include?(request.params["status"]) ? request.params["status"] : "all"
      cards = @store.cards_for(request.user, status: filter)
      page(200, :index, request, title: Texts.t(:cards_title), cards: cards, filter: filter, today: @today.call)
    end

    def new_card(request)
      card = Card.new(owner_id: request.user.id, title: "")
      page(200, :form, request, title: Texts.t(:new_card), card: card, errors: [], action: "/cards")
    end

    def create(request)
      card = Card.new(owner_id: request.user.id, **form_values(request))
      if card.valid?
        @store.add_card(card)
        redirect("/cards/#{card.token}")
      else
        page(422, :form, request, title: Texts.t(:new_card), card: card, errors: card.errors, action: "/cards")
      end
    end

    def show(request, token)
      card = owned_card(request, token) or return not_found(request)
      page(200, :show, request, title: card.title, card: card, today: @today.call)
    end

    def edit(request, token)
      card = owned_card(request, token) or return not_found(request)
      page(200, :form, request, title: Texts.t(:edit_card), card: card, errors: [], action: "/cards/#{card.token}")
    end

    def update(request, token)
      card = owned_card(request, token) or return not_found(request)
      before = { title: card.title, notes: card.notes, due_on: card.due_on }
      card.assign(**form_values(request))
      return redirect("/cards/#{card.token}") if card.valid?

      errors = card.errors
      shown = Card.new(owner_id: card.owner_id, token: card.token, status: card.status, **form_values(request))
      card.assign(**before)
      page(422, :form, request, title: Texts.t(:edit_card), card: shown, errors: errors, action: "/cards/#{card.token}")
    end

    def change_status(request, token, change)
      card = owned_card(request, token) or return not_found(request)
      card.public_send(change)
      redirect("/cards/#{card.token}")
    end

    def confirm_delete(request, token)
      card = owned_card(request, token) or return not_found(request)
      page(200, :delete, request, title: Texts.t(:delete_title), card: card)
    end

    def delete(request, token)
      card = owned_card(request, token) or return not_found(request)
      @store.delete_card(card)
      redirect("/cards")
    end

    def owned_card(request, token)
      card = @store.find_card(token)
      card if card&.owned_by?(request.user)
    end

    def form_values(request)
      { title: request.params["title"], notes: request.params["notes"], due_on: request.params["due_on"] }
    end

    def page(status, template, request, **locals)
      Response.new(status, View.render(template, user: request.user, **locals), nil)
    end

    def redirect(location)
      Response.new(303, "", location)
    end

    def not_found(request)
      page(404, :message, request, title: Texts.t(:not_found_title), message: Texts.t(:not_found))
    end

    def sign_in_required
      body = View.render(:message, user: nil, title: Texts.t(:sign_in_title), message: Texts.t(:sign_in_required))
      Response.new(401, body, nil)
    end
  end
end
