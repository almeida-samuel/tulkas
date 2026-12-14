require_relative "case"

module Tulkas
  # The case folders of one repository, read from disk every time. Nothing here writes.
  class Repository
    CASES = "docs/tulkas/cases"
    WORKTREES = ".tulkas/worktrees"

    attr_reader :name, :location, :sessions, :context

    def initialize(root, name:, location:, sessions: [], context: "", openers: nil)
      @root = root
      @name = name
      @location = location
      @sessions = sessions
      @context = context
      @openers = openers
    end

    # Newest first, with the ones waiting for the operator at the top.
    def cases
      @cases ||= folders.map { |id, path| Case.new(self, id, path) }.sort_by(&:id).reverse
        .partition(&:waiting?).flatten
    end

    def open_cases = cases.reject(&:closed?)

    def closed_cases = cases.select(&:closed?)

    def find(id)
      path = folders[id]
      Case.new(self, id, path) if path
    end

    # Whether the session that opened a case can take an answer now, and that session if it is running.
    def conversation(case_id)
      opener = JSON.parse(File.read("#{@openers}/#{case_id}.json"))
      session = sessions.find { |item| item.session_id == opener["session"] }
      state =
        if session.nil? then :ready
        elsif session.needs_permission? then :needs_permission
        elsif session.busy? then :busy
        elsif session.background then :ready
        else :in_terminal
        end
      [state, session]
    rescue SystemCallError, JSON::ParserError
      [:unknown, nil]
    end

    private

    # A worktree also holds older cases that were committed to its branch, so the same case can
    # appear more than once. Later entries win: copies in other worktrees, then the checkout,
    # then the case's own worktree.
    def folders
      worktrees = Dir.glob("#{@root}/#{WORKTREES}/*/#{CASES}/*/")
      own, copies = worktrees.partition { |path| worktree_name(path) == File.basename(path) }

      (copies + Dir.glob("#{@root}/#{CASES}/*/") + own).to_h { |path| [File.basename(path), path.chomp("/")] }
    end

    def worktree_name(path)
      path.delete_prefix("#{@root}/#{WORKTREES}/").split("/").first
    end
  end
end
