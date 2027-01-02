require "json"
require "digest"

# Sends the leaderboards, the achievements and the challenge in SnakeByte.gamekit to App Store Connect. What is there already gets the
# texts from here, and nothing is taken away.
module GameCenter
  module_function

  PLACE = File.expand_path("../../SnakeByte.gamekit", __dir__)
  THINGS = JSON.parse(File.read(File.join(PLACE, "gameCenterResources.json")))["resources"]

  def send!(app)
    @store = Spaceship::ConnectAPI.client.tunes_request_client
    @detail = find("v1/apps/#{app.id}/gameCenterDetail") || make("gameCenterDetails", {}, app: ["apps", app.id])
    THINGS["leaderboards"].each { |board| send("Leaderboard", board, THINGS["leaderboardLocalizations"], THINGS["leaderboardImages"]) }
    THINGS["achievements"].each { |trophy| send("Achievement", trophy, THINGS["achievementLocalizations"], THINGS["achievementImages"]) }
    THINGS["challenges"].each { |challenge| send_challenge(challenge) }
    # every version says for itself whether it uses Game Center
    app.get_app_store_versions.select { |version| version.app_version_state == "PREPARE_FOR_SUBMISSION" }.each do |version|
      on = find("v1/appStoreVersions/#{version.id}/gameCenterAppVersion")
      if on.nil?
        make("gameCenterAppVersions", {}, appStoreVersion: ["appStoreVersions", version.id])
      elsif !on["attributes"]["enabled"]
        @store.patch("v1/gameCenterAppVersions/#{on["id"]}", { data: { type: "gameCenterAppVersions", id: on["id"], attributes: { enabled: true } } })
      end
      puts "#{version.platform} #{version.version_string} uses Game Center"
    end
  end

  # `kind` is a Leaderboard or an Achievement
  def send(kind, thing, texts, images)
    name = thing["vendorIdentifier"]
    @there ||= {}
    there = (@there[kind] ||= list("v1/gameCenterDetails/#{@detail["id"]}/gameCenter#{kind}s").to_h { |one| [one["attributes"]["vendorIdentifier"], one] })
    one = there[name] ||= make("gameCenter#{kind}s", in_days(thing.except("archived")), gameCenterDetail: ["gameCenterDetails", @detail["id"]])
    pages = list("v1/gameCenter#{kind}s/#{one["id"]}/localizations", include: "gameCenter#{kind}Image").to_h { |page| [page["attributes"]["locale"], page] }
    texts[name].each do |text|
      # App Store Connect cuts off the space before "points", and Game Center puts none there. This one stays.
      words, page = text.except("localID").transform_values { |word| word.sub(/\A /, "\u00A0") }, pages[text["locale"]]
      if page.nil?
        page = make("gameCenter#{kind}Localizations", words, "gameCenter#{kind}" => ["gameCenter#{kind}s", one["id"]])
      elsif words.any? { |key, value| page["attributes"][key] != value }
        @store.patch("v1/gameCenter#{kind}Localizations/#{page["id"]}", { data: { type: "gameCenter#{kind}Localizations", id: page["id"], attributes: words.except("locale") } })
      end
      image = images.fetch(text["localID"]).first["url"]
      next if page.dig("relationships", "gameCenter#{kind}Image", "data")
      upload("gameCenter#{kind}Images", File.join(PLACE, image), "gameCenter#{kind}Localization" => ["gameCenter#{kind}Localizations", page["id"]])
    end
    puts "#{name} in #{texts[name].size} languages"
  end

  # Xcode writes P7D and WEEKLY for a week. App Store Connect wants the same in hours, and in days.
  def in_days(thing)
    return thing unless thing["recurrenceRule"]
    weeks = thing["recurrenceRule"][/\AFREQ=WEEKLY;INTERVAL=(\d+)\z/, 1] or return thing
    thing.merge("recurrenceRule" => "FREQ=DAILY;INTERVAL=#{weeks.to_i * 7}", "recurrenceDuration" => "PT#{thing["recurrenceDuration"][/\AP(\d+)D\z/, 1].to_i * 24}H")
  end

  # A challenge has its texts in a version, and one picture for all languages.
  def send_challenge(thing)
    name = thing["vendorIdentifier"]
    one = list("v1/gameCenterDetails/#{@detail["id"]}/gameCenterChallenges").find { |one| one["attributes"]["vendorIdentifier"] == name }
    one ||= make("gameCenterChallenges", thing.except("archived"), gameCenterDetail: ["gameCenterDetails", @detail["id"]])
    board = @there["Leaderboard"].fetch(THINGS["challengeLeaderboardRelationships"][name].first["leaderboardLocalID"])
    @store.patch("v1/gameCenterChallenges/#{one["id"]}/relationships/leaderboard", { data: { type: "gameCenterLeaderboards", id: board["id"] } })
    version = list("v1/gameCenterChallenges/#{one["id"]}/versions").last || make("gameCenterChallengeVersions", {}, challenge: ["gameCenterChallenges", one["id"]])
    pages = list("v1/gameCenterChallengeVersions/#{version["id"]}/localizations").to_h { |page| [page["attributes"]["locale"], page] }
    THINGS["challengeLocalizations"][name].each do |text|
      words, page = text.except("localID"), pages[text["locale"]]
      if page.nil?
        make("gameCenterChallengeLocalizations", words, version: ["gameCenterChallengeVersions", version["id"]])
      elsif words.any? { |key, value| page["attributes"][key] != value }
        @store.patch("v1/gameCenterChallengeLocalizations/#{page["id"]}", { data: { type: "gameCenterChallengeLocalizations", id: page["id"], attributes: words.except("locale") } })
      end
    end
    unless find("v1/gameCenterChallengeVersions/#{version["id"]}/defaultImage")
      upload("gameCenterChallengeImages", File.join(PLACE, THINGS["challengeDefaultImages"][name]["url"]), version: ["gameCenterChallengeVersions", version["id"]])
    end
    puts "#{name} in #{THINGS["challengeLocalizations"][name].size} languages"
  end

  def upload(type, path, **parents)
    bytes = File.binread(path)
    image = make(type, { fileName: File.basename(path), fileSize: bytes.size }, **parents)
    Spaceship::ConnectAPI::FileUploader.upload(image["attributes"]["uploadOperations"], bytes)
    @store.patch("v1/#{type}/#{image["id"]}", { data: { type: type, id: image["id"], attributes: { uploaded: true } } })
  end

  def make(type, attributes, **parents)
    relationships = parents.to_h { |name, (kind, id)| [name, { data: { type: kind, id: id } }] }
    @store.post("v1/#{type}", { data: { type: type, attributes: attributes, relationships: relationships } }).body["data"]
  end

  def list(path, **more)
    @store.get(path, { limit: 200 }.merge(more)).body["data"]
  end

  # nil if there is none yet
  def find(path)
    @store.get(path, {}).body["data"]
  rescue Spaceship::UnexpectedResponse => error
    raise unless error.message.include?("does not exist") || error.message.include?("NOT_FOUND")
  end
end
