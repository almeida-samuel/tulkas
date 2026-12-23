require "erubi"
require "logger"
require "redcarpet"
require "sinatra/base"
require_relative "agent_tree"
require_relative "helpers"

module Tulkas
  class App < Sinatra::Base
    # Only this machine may ask, and the addresses the operator allowed (a tunnel, for example): a web
    # page elsewhere can't reach the cases through another host name.
    ALLOWED_HOSTS = ENV["TULKAS_HOSTS"].to_s.split.freeze
    # The check logs every request it lets through, which would cover the status screen.
    HOST_CHECK = {permitted_hosts: %w[localhost 127.0.0.1 [::1]] + ALLOWED_HOSTS, logger: Logger.new(IO::NULL)}.freeze
    MAX_TEXT = 20_000
    VIEWS = %w[tasks activity answers documents].freeze
    # What a narrow screen shows of a case, one at a time. A wide one shows them all.
    SECTIONS = %w[questions agents details].freeze
    # Case files are data, so nothing in them may run as code in the page.
    CONTENT_SECURITY_POLICY = "default-src 'self'; style-src 'self' 'unsafe-inline'; " \
      "base-uri 'none'; form-action 'self'; frame-ancestors 'none'"

    set :root, File.expand_path("..", __dir__)
    set :environment, :production
    set :erb, escape_html: true
    set :host_authorization, HOST_CHECK
    set :static_cache_control, [:no_cache]

    helpers Helpers

    before do
      headers "content-security-policy" => CONTENT_SECURITY_POLICY, "cache-control" => "no-store"
    end

    get "/" do
      erb :home
    end

    # Pages that belong to no repository. None can be named "-" and have pages under it.
    get "/-/new" do
      erb :new_case
    end

    post "/-/cases" do
      name, context = params[:place].to_s.split
      repository = settings.workspace.find(name.to_s)
      text = submitted(:request)
      @error = "Choose where the case runs." unless repository && place?(repository, context)
      @error ||= "Describe what you need." if text.empty?
      @error ||= run { settings.host_requests.start_case(repository, context:, text:) }
      @error ? [422, erb(:new_case)] : redirect(to(repository_path(repository)), 303)
    end

    get "/-/tulkas" do
      erb :tulkas
    end

    post "/-/tulkas" do
      text = submitted(:message)
      @error = "Write a message." if text.empty?
      @error ||= run { settings.host_requests.chat(text:) }
      @error ? [422, erb(:tulkas)] : redirect(to("/-/tulkas"), 303)
    end

    post "/-/tulkas/new" do
      @error = run { settings.host_requests.new_chat }
      @error ? [422, erb(:tulkas)] : redirect(to("/-/tulkas"), 303)
    end

    # Takes the closed cases off the menu. The page of each repository still lists them.
    post "/-/closed/clear" do
      closed = menu.fetch("Closed", [])
      @error = run { settings.host_requests.clear_closed(closed) } if closed.any?
      @error ? [422, erb(:home)] : redirect(request.referer || to("/"), 303)
    end

    get "/-/how-it-works" do
      @contexts = settings.workspace.contexts
      @context = @contexts.include?(params[:team]) ? params[:team] : @contexts.first
      team = settings.workspace.team(@context)
      @tree = AgentTree.new(team) if team
      erb :how_it_works
    end

    get "/:repository" do
      @repository = find_repository
      erb :repository
    end

    get "/:repository/cases/:id" do
      @case = find_case
      show_case
    end

    post "/:repository/cases/:id/answers" do
      @case = find_case
      question = @case.questions.find { |item| item.id == params[:question] }
      answer = question ? answer_to(question) : ""
      @error = "This question was already answered." unless question
      @error ||= "Choose an option or write an answer." if answer.empty?
      @error ||= run { settings.host_requests.answer_case(@case, end_terminal: params[:end_terminal] == "1", text: "Operator's answer to #{question.id} of case #{@case.id}:\n\n#{answer}") }
      @error ? [422, show_case] : redirect("#{request.path.delete_suffix("/answers")}?show=agents", 303)
    end

    get "/:repository/cases/:id/tasks/:task_id" do
      @case = find_case
      @task = @case.task(params[:task_id]) || halt(404)
      erb :task
    end

    get "/:repository/cases/:id/documents/*" do
      @case = find_case
      @name = params[:splat].first
      content = @case.document(@name) || halt(404)
      @text = content.dup.force_encoding("UTF-8")
      @text = nil if !@text.valid_encoding? || @text.include?("\0")
      erb :document
    end

    not_found { erb :not_found }

    private

    def submitted(name)
      params[name].to_s.gsub("\r\n", "\n").strip[0, MAX_TEXT]
    end

    def show_case
      @view = VIEWS.include?(params[:view]) ? params[:view] : VIEWS.first
      @sections = @case.questions.any? ? SECTIONS : SECTIONS.drop(1)
      @section = [params[:show], ("details" if params[:view])].find { |name| @sections.include?(name) } || @sections.first
      @section = "questions" if @error && @case.questions.any?
      team = settings.workspace.team(@case.context)
      @tree = AgentTree.new(team, @case) if team
      erb :case
    end

    # The chosen options, each under its question when there are several, then the operator's words.
    def answer_to(question)
      chosen = question.parts.each_with_index.filter_map do |part, index|
        options = part.options.map(&:text) & Array(params["choice-#{index}"])
        next if options.empty?
        part.text ? "#{part.text}\n#{options.map { |option| "- #{option}" }.join("\n")}" : options.join("\n")
      end
      [*chosen, submitted(:answer)].reject(&:empty?).join("\n\n")
    end

    # A repository runs its own context, or any deployed one when it doesn't set one.
    def place?(repository, context)
      repository.context.empty? ? settings.workspace.contexts.include?(context) : context.nil?
    end

    # The error to show, if the host could not do it.
    def run
      result = yield
      result.message unless result.ok
    end

    def find_repository
      settings.workspace.find(params[:repository]) || halt(404)
    end

    def find_case
      @repository = find_repository
      @repository.find(params[:id]) || halt(404)
    end
  end
end
