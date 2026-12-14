# Run in the image: see ui/README.md
require "fileutils"
require "minitest/autorun"
require "rack/test"
require "tmpdir"
require_relative "../lib/access"
require_relative "../lib/app"
require_relative "../lib/host_requests"
require_relative "../lib/workspace"

class WebTest < Minitest::Test
  include Rack::Test::Methods

  ID = "20261201120000-sample-case"

  def app = Tulkas::App

  def setup
    @state = Dir.mktmpdir
    @root = add_repository("shop", "/home/sam/shop")
    app.set :workspace, workspace
    header "Host", "localhost"
  end

  def teardown = FileUtils.remove_entry(@state)

  def write(name, content, folder: "docs/tulkas/cases/#{ID}")
    file = File.join(@root, folder, name)
    FileUtils.mkdir_p(File.dirname(file))
    File.write(file, content.is_a?(String) ? content : JSON.generate(content))
  end

  def add_repository(name, path)
    files = File.join(@state, "repositories", name, "files")
    FileUtils.mkdir_p(files)
    File.write(File.join(@state, "repositories", name, "path"), path)
    files
  end

  def add_sessions(*sessions)
    File.write(File.join(@state, "sessions.json"), JSON.generate(sessions))
  end

  def workspace = Tulkas::Workspace.new(@state, home: "/home/sam")

  def the_case = workspace.find("shop").find(ID)

  def test_every_repository_is_listed_with_its_sessions
    add_repository("lab", "/home/sam/lab")
    add_sessions({name: "Fix the cart", status: "busy", cwd: "/home/sam/shop/app"}, {name: "Elsewhere", status: "idle", cwd: "/home/sam/shop-two"})
    get "/"
    assert_includes last_response.body, "~/shop"
    assert_includes last_response.body, "~/lab"
    assert_includes last_response.body, "Fix the cart"
    refute_includes last_response.body, "Elsewhere"
    assert_equal ["shop", "lab"], workspace.repositories.map(&:name)
  end

  def test_repository_waiting_for_the_operator_comes_first
    add_repository("lab", "/home/sam/lab")
    add_sessions({name: "Lab", status: "busy", cwd: "/home/sam/lab"})
    write "tasks.json", [{id: "T001", role: "operator", type: "human", status: "awaiting-human"}]
    assert_equal ["shop", "lab"], workspace.repositories.map(&:name)
  end

  def test_nothing_running
    FileUtils.rm_r(File.join(@state, "repositories", "shop"))
    get "/"
    assert_includes last_response.body, "No Claude Code session is running"
  end

  def test_repository_without_cases
    get "/shop"
    assert last_response.ok?
    assert_includes last_response.body, "no cases yet"
    get "/unknown"
    assert_equal 404, last_response.status
  end

  def test_pending_human_request_shows_what_was_asked
    write "tasks.json", [
      {id: "T001", role: "lead", type: "work", parent: nil, status: "waiting"},
      {id: "T002", role: "operator", type: "human", parent: "T001", status: "awaiting-human", human_request: "HR-001"}
    ]
    write "tasks/T001.json", {task_id: "T001", response: {human_requests: [{kind: "approval", what: "Approve the plan"}]}}

    assert_equal "waiting-for-you", the_case.status
    get "/shop/cases/#{ID}"
    assert_includes last_response.body, "Approve the plan"
  end

  def test_case_response_waits_until_it_is_answered
    write "tasks.json", [{id: "T001", role: "lead", type: "work", status: "completed"}]
    sent = %({"ts":"2026-12-01T12:00:00Z","type":"case-response","task_id":"T001","data":{"type":"deliverable","summary":"Done"}}\n)
    write "events.jsonl", sent
    assert_equal "waiting-for-you", the_case.status

    write "events.jsonl", sent + %({"ts":"2026-12-01T12:01:00Z","type":"human-response","data":{}}\n)
    assert_equal "idle", the_case.status
  end

  def test_events_that_name_their_type_event
    write "events.jsonl", %({"ts":"2026-12-01T12:00:00Z","event":"case-closed","data":{}}\n)
    assert_equal "closed", the_case.status
  end

  def test_closed_case_keeps_its_folded_tasks
    write "metadata.json", {closed_at: "2026-12-01T13:00:00Z", closure: {reason: "delivered"}}
    write "tasks.json", [{id: "T001", role: "lead", status: "completed", input: {goal: "Folded input"}}]
    assert_equal "closed", the_case.status
    get "/shop/cases/#{ID}/tasks/T001"
    assert_includes last_response.body, "Folded input"
  end

  def test_reads_cases_from_before_version_one
    write "tasks.json", {case_id: ID, tasks: [{id: "T001", role: "lead", status: "completed"}]}
    write "tasks/T001/output.json", {summary: "Old format"}
    get "/shop/cases/#{ID}/tasks/T001"
    assert_includes last_response.body, "Old format"
  end

  def test_the_case_own_worktree_wins_over_other_copies
    write "request.md", "checkout"
    write "request.md", "own", folder: ".tulkas/worktrees/#{ID}/docs/tulkas/cases/#{ID}"
    write "request.md", "stale", folder: ".tulkas/worktrees/another-case/docs/tulkas/cases/#{ID}"
    assert_equal "own", the_case.request
    assert_equal 1, workspace.find("shop").cases.size
  end

  def test_half_written_files_do_not_break_the_page
    write "tasks.json", %([{"id": "T0)
    write "events.jsonl", %({"ts":"2026-12-01T12:00:00Z","type":"case-opened"}\n{"ts":)
    Tulkas::App::VIEWS.each do |view|
      get "/shop/cases/#{ID}?view=#{view}"
      assert last_response.ok?, view
    end
  end

  def test_case_content_is_never_treated_as_html
    attack = "<script>alert(1)</script>"
    write "request.md", attack
    write "artifacts/plan.md", attack
    write "tasks.json", [{id: "T001", role: attack, type: attack, status: attack, input: {attack => attack}}]
    ["", "/tasks/T001", "/documents/artifacts/plan.md"].each do |path|
      get "/shop/cases/#{ID}#{path}"
      assert last_response.ok?, path
      refute_includes last_response.body, "<script>alert", path
    end
  end

  def test_documents_cannot_lead_outside_the_case
    write "secret.txt", "secret", folder: "."
    write "artifacts/plan.md", "plan"
    File.symlink(File.join(@root, "secret.txt"), File.join(@root, "docs/tulkas/cases", ID, "artifacts/link.txt"))
    ["artifacts/link.txt", "../../../../secret.txt", "..%2F..%2F..%2F..%2Fsecret.txt", "tasks.json"].each do |name|
      get "/shop/cases/#{ID}/documents/#{name}"
      refute_includes last_response.body, "secret\n", name
      assert_equal 404, last_response.status, name
    end
  end

  def test_other_host_names_are_refused
    header "Host", "evil.example"
    get "/"
    assert_equal 403, last_response.status
  end

  # --- Starting and answering cases

  Host = Struct.new(:calls, :result) do
    def start_case(repository, **options) = record(:start, repository.name, options)

    def answer_case(item, **options) = record(:answer, item.id, options)

    def record(*call)
      calls << call
      result
    end
  end

  def host(ok: true, message: "")
    Host.new([], Tulkas::HostRequests::Result.new(ok:, message:)).tap { |host| app.set :host_requests, host }
  end

  def ask(options: nil)
    write "tasks.json", [
      {id: "T001", role: "lead", type: "work", status: "waiting"},
      {id: "T002", role: "operator", type: "human", parent: "T001", status: "awaiting-human", human_request: "HR-001"}
    ]
    write "tasks/T001.json", {response: {human_requests: [{kind: "judgment", what: "Which one?", options:}.compact]}}
  end

  def opened_by(session)
    folder = File.join(@state, "repositories/shop/openers")
    FileUtils.mkdir_p(folder)
    File.write(File.join(folder, "#{ID}.json"), JSON.generate(session:, folder: "/home/sam/shop"))
  end

  def session(**values)
    add_sessions({id: "abc", sessionId: "s1", name: "Runs it", kind: "background", cwd: "/home/sam/shop", **values})
  end

  def test_a_new_case_goes_to_the_host
    File.write(File.join(@state, "contexts"), "lab\nstore\n")
    calls = host.calls
    post "/shop/cases", request: "Fix\r\nit ", context: "store"
    assert_equal 303, last_response.status
    assert_equal [[:start, "shop", {context: "store", text: "Fix\nit"}]], calls
  end

  def test_a_case_that_cannot_start_says_why_and_keeps_the_text
    File.write(File.join(@state, "contexts"), "lab\n")
    host(ok: false, message: "Workspace not trusted.")
    post "/shop/cases", request: "Fix it"
    assert_equal 422, last_response.status
    assert_includes last_response.body, "Workspace not trusted."
    assert_includes last_response.body, ">Fix it</textarea>"
  end

  def test_an_answer_goes_to_the_host_with_its_option_and_details
    ask options: [{option: "Plan A", consequence: "Slower"}]
    opened_by "s1"
    calls = host.calls
    get "/shop/cases/#{ID}"
    assert_includes last_response.body, %(value="Plan A")
    post "/shop/cases/#{ID}/answers", question: "HR-001", option: "Plan A", answer: "Keep it small"
    assert_equal 303, last_response.status
    assert_equal "Operator's answer to HR-001 of case #{ID}:\n\nPlan A\n\nKeep it small", calls.first.last[:text]
  end

  def test_empty_and_outdated_answers_are_refused
    ask
    opened_by "s1"
    calls = host.calls
    post "/shop/cases/#{ID}/answers", question: "HR-001", answer: " "
    assert_equal 422, last_response.status
    post "/shop/cases/#{ID}/answers", question: "HR-999", answer: "Yes"
    assert_equal 422, last_response.status
    assert_empty calls
  end

  def test_the_answer_form_appears_only_when_the_session_can_take_it
    ask
    form = "Send answer"
    get "/shop/cases/#{ID}"
    refute_includes last_response.body, form, "unknown session"

    opened_by "s1"
    {
      {status: "idle", state: "blocked"} => true,
      {status: "busy", state: "working"} => false,
      {status: "idle", state: "blocked", waitingFor: "permission"} => false,
      {status: "idle", kind: "interactive"} => false
    }.each do |values, shown|
      session(**values)
      get "/shop/cases/#{ID}"
      assert_equal shown, last_response.body.include?(form), values.inspect
    end

    add_sessions
    get "/shop/cases/#{ID}"
    assert_includes last_response.body, form, "session not running"
  end

  def test_requests_are_files_the_host_answers
    folder = Dir.mktmpdir
    host = Thread.new do
      sleep 0.05 until (file = Dir.glob("#{folder}/*.json").first)
      content = JSON.parse(File.read(file))
      File.delete(file)
      File.write("#{folder}/results.tmp", JSON.generate(ok: true, message: content["text"]))
      FileUtils.mkdir_p("#{folder}/results")
      File.rename("#{folder}/results.tmp", "#{folder}/results/#{File.basename(file)}")
    end
    result = Tulkas::HostRequests.new(requests: folder, results: "#{folder}/results").start_case(workspace.find("shop"), context: nil, text: "Hi")
    assert_equal [true, "Hi"], [result.ok, result.message]
  ensure
    host.join
    FileUtils.remove_entry(folder)
  end
end

class AccessTest < Minitest::Test
  include Rack::Test::Methods

  def app = Tulkas::Access.new(->(_) { [200, {}, ["inside"]] }, key: "secret")

  def setup = header("Host", "127.0.0.1:4747")

  def test_only_the_key_opens_the_page_and_the_browser_remembers_it
    get "/"
    assert_equal 403, last_response.status
    get "/?key=wrong"
    assert_equal 403, last_response.status
    get "/?key=secret"
    assert_equal "/", last_response["location"]
    assert_match(/httponly/i, last_response["set-cookie"])
    assert_match(/samesite=strict/i, last_response["set-cookie"])
    get "/", {}, "HTTP_COOKIE" => "tulkas_key=secret"
    assert_equal "inside", last_response.body
  end

  def test_other_sites_cannot_send_forms
    [nil, "null", "http://evil.example", "http://127.0.0.1:3000"].each do |origin|
      post "/shop/cases", {}, {"HTTP_COOKIE" => "tulkas_key=secret", "HTTP_ORIGIN" => origin}.compact
      assert_equal 403, last_response.status, origin.inspect
    end
    post "/shop/cases", {}, "HTTP_COOKIE" => "tulkas_key=secret", "HTTP_ORIGIN" => "http://127.0.0.1:4747"
    assert_equal "inside", last_response.body
  end

  def test_localhost_moves_to_the_address_that_keeps_the_key
    header "Host", "localhost:4747"
    get "/shop?view=tasks"
    assert_equal "http://127.0.0.1:4747/shop?view=tasks", last_response["location"]
  end
end
