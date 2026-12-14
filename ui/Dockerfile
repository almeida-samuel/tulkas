FROM ruby:4.0.9-slim AS gems
RUN apt-get update -qq && apt-get install --yes --no-install-recommends build-essential libyaml-dev
WORKDIR /app
COPY Gemfile Gemfile.lock ./
RUN bundle config set frozen true && bundle install

FROM ruby:4.0.9-slim
RUN apt-get update -qq && apt-get install --yes --no-install-recommends tzdata && rm -rf /var/lib/apt/lists/*
COPY --from=gems /usr/local/bundle /usr/local/bundle
WORKDIR /app
COPY . .
ENV HOME=/tmp
EXPOSE 4747
CMD ["ruby", "server.rb"]
