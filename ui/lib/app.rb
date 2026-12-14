require "erubi"
require "logger"
require "redcarpet"
require "sinatra/base"
require_relative "helpers"

module Tulkas
  class App < Sinatra::Base
    # Only this machine may ask: a web page elsewhere can't reach the cases through another host name.
    # The check logs every request it lets through, which would cover the status screen.
    HOST_CHECK = {permitted_hosts: %w[localhost 127.0.0.1 [::1]], logger: Logger.new(IO::NULL)}.freeze
    MAX_TEXT = 20_000
    VIEWS = %w[tasks activity answers documents].freeze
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
      @repositories = settings.workspace.repositories
      erb :repositories
    end

    get "/:repository" do
      @repository = find_repository
      erb :repository
    end

    post "/:repository/cases" do
      @repository = find_repository
      text = submitted(:request)
      @error = "Describe what you need." if text.empty?
      @error ||= run { settings.host_requests.start_case(@repository, context: chosen_context, text:) }
      @error ? [422, erb(:repository)] : redirect(to("/#{params[:repository]}"), 303)
    end

    get "/:repository/cases/:id" do
      @case = find_case
      @view = VIEWS.include?(params[:view]) ? params[:view] : VIEWS.first
      erb :case
    end

    post "/:repository/cases/:id/answers" do
      @case = find_case
      @view = VIEWS.first
      question = @case.questions.find { |item| item.id == params[:question] }
      answer = [submitted(:option), submitted(:answer)].reject(&:empty?).join("\n\n")
      @error = "This question was already answered." unless question
      @error ||= "Choose an option or write an answer." if answer.empty?
      @error ||= run { settings.host_requests.answer_case(@case, text: "Operator's answer to #{question.id} of case #{@case.id}:\n\n#{answer}") }
      @error ? [422, erb(:case)] : redirect(request.path.delete_suffix("/answers"), 303)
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

    def chosen_context
      params[:context] if @repository.context.empty? && settings.workspace.contexts.include?(params[:context])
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
