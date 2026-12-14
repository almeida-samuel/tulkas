require "rack"

module Tulkas
  # Lets in only a browser that has opened the address `tulkas web` prints, which carries a key.
  # Pages can start Claude Code on the host, and the port alone protects nothing: other programs,
  # other containers, and other sites in the browser can all reach it.
  class Access
    COOKIE = "tulkas_key"
    YEAR = 365 * 24 * 60 * 60
    PUBLIC_FILES = %w[/style.css /archivo.woff2 /favicon.png /logo-vertical.png].freeze

    def initialize(app, key:)
      raise ArgumentError, "the access key is missing" if key.to_s.empty?
      @app = app
      @key = key
    end

    def call(env)
      request = Rack::Request.new(env)
      return @app.call(env) if PUBLIC_FILES.include?(request.path_info)
      # Browsers send a cookie to every port of a host name. Development servers use localhost, so
      # the key is kept under 127.0.0.1, where they don't see it.
      return redirect("http://127.0.0.1:#{request.port}#{request.fullpath}") if request.get? && request.host == "localhost"
      return sign_in(request) if request.get? && valid?(request.GET["key"])
      return refuse unless valid?(request.cookies[COOKIE])
      return refuse unless request.get? || request.head? || env["HTTP_ORIGIN"] == request.base_url

      @app.call(env)
    end

    private

    def valid?(key)
      key.is_a?(String) && Rack::Utils.secure_compare(key, @key)
    end

    def sign_in(request)
      response = redirect(request.path)
      Rack::Utils.set_cookie_header!(response[1], COOKIE, {value: @key, path: "/", httponly: true, same_site: :strict, secure: request.ssl?, max_age: YEAR})
      response
    end

    def redirect(location)
      [302, {"location" => location, "cache-control" => "no-store"}, []]
    end

    def refuse
      [403, {"content-type" => "text/html; charset=utf-8", "cache-control" => "no-store"}, [<<~HTML]]
        <!DOCTYPE html><html lang="en"><meta charset="utf-8"><title>Tulkas</title><link rel="stylesheet" href="/style.css">
        <main><h1>Open the address from the terminal</h1>
        <p>This page needs the full address that <code>tulkas web</code> shows, with its key. This browser remembers it after the first time.</p></main></html>
      HTML
    end
  end
end
