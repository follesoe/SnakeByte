require "deliver"
require "digest/md5"
require "fastimage"
require "json"
require "open3"

# What is in the App Store besides the app. Apple refuses what has the wrong size or is too long, some of it only after hours, so all of it
# is looked through here first.
module Store
  HERE = File.expand_path("..", __dir__)
  TEXTS = File.join(HERE, "metadata")
  PICTURES = File.join(HERE, "screenshots")
  WIDE = File.join(HERE, "creative")
  FILMS = File.join(HERE, "previews")
  AGE = File.join(HERE, "age_rating.json")
  PURCHASE = File.join(HERE, "purchase.json")

  # The kinds of pictures and films for each platform. The name of a film is its kind, in small letters. fastlane does not know those for
  # Apple TV and Apple Vision Pro yet, so the films go to App Store Connect from here.
  PLATFORMS = {
    "ios" => { pictures: %w[APP_IPHONE_67 APP_IPHONE_DUO APP_IPAD_PRO_3GEN_129], films: { "IPHONE_67" => [886, 1920], "IPAD_PRO_3GEN_129" => [1600, 1200] } },
    "osx" => { pictures: %w[APP_DESKTOP], films: { "DESKTOP" => [1920, 1080] } },
    "appletvos" => { pictures: %w[APP_APPLE_TV], films: { "APPLE_TV" => [1920, 1080] } },
    "xros" => { pictures: %w[APP_APPLE_VISION_PRO], films: { "APPLE_VISION_PRO" => [3840, 2160] } }
  }.freeze
  # How long a text may be, and whether every language has its own
  LIMITS = { "subtitle" => 30, "keywords" => 100, "promotional_text" => 170, "description" => 4000, "apple_tv_privacy_policy" => 4000 }.freeze
  ONCE = { "name" => 30, "support_url" => 255, "marketing_url" => 255, "privacy_url" => 255 }.freeze
  # Apple shows the middle of them everywhere, and may cut off the rest.
  WIDE_PICTURES = {
    "header.png" => ["PRODUCT_PAGE_HEADER_ASSET", [3840, 1646]],
    "search.jpg" => ["APP_STORE_SEARCH_RESULTS_ASSET", [2880, 1920]]
  }.freeze

  module_function

  def locales
    Dir.children(TEXTS).select { |name| File.directory?(File.join(TEXTS, name)) && !%w[default review_information].include?(name) }.sort
  end

  # The one that the project gives the app
  def version
    File.read(File.join(HERE, "../SnakeByte.xcodeproj/project.pbxproj"))[/MARKETING_VERSION = ([\d.]+);/, 1]
  end

  # MARK: Before anything is sent

  def check!(platforms)
    check_texts!
    check_pictures!(platforms)
    check_films!(platforms)
    puts "Everything is there, and Apple's rules for sizes and lengths are kept."
  end

  def check_texts!
    wrong = []
    locales.each do |locale|
      wrong << "#{locale} is not a language of the App Store" unless Deliver::Languages::ALL_LANGUAGES.include?(locale)
      LIMITS.each { |name, limit| wrong << text_trouble(File.join(TEXTS, locale, "#{name}.txt"), limit) }
      # there is nothing new in the first version, and App Store Connect refuses such a text then
      wrong << "#{locale} has release notes, but this is the first version" if version == "1.0" && File.exist?(File.join(TEXTS, locale, "release_notes.txt"))
    end
    ONCE.each { |name, limit| wrong << text_trouble(File.join(TEXTS, "default", "#{name}.txt"), limit) }
    purchase["texts"].each do |locale, (name, description)|
      wrong << "The name of the purchase is too long in #{locale}: #{name.length} of 30" if name.length > 30
      wrong << "The description of the purchase is too long in #{locale}: #{description.length} of 45" if description.length > 45
    end
    wrong << "The purchase has other languages than the page" unless purchase["texts"].keys.sort == locales
    stop!(wrong)
    puts "Texts in #{locales.size} languages: #{locales.join(", ")}"
  end

  def text_trouble(path, limit)
    return "#{short(path)} is missing" unless File.exist?(path)
    length = File.read(path, encoding: "UTF-8").strip.length
    return "#{short(path)} is empty" if length.zero?
    "#{short(path)} is too long: #{length} of #{limit}" if length > limit
  end

  def check_pictures!(platforms)
    wrong = []
    platforms.each do |platform|
      counts = locales.to_h do |locale|
        paths = Dir.glob(File.join(PICTURES, platform, locale, "*.{png,jpg,jpeg}"))
        kinds = paths.map do |path|
          kind = Deliver::AppScreenshot.calculate_display_type(path)
          wrong << "#{short(path)} has the wrong size: #{FastImage.size(path)&.join(" x ")}" unless PLATFORMS[platform][:pictures].include?(kind)
          wrong << "#{short(path)} can be seen through" if File.extname(path) == ".png" && seen_through?(path)
          kind
        end
        [locale, kinds.tally]
      end
      PLATFORMS[platform][:pictures].each do |kind|
        numbers = counts.transform_values { |kinds| kinds[kind].to_i }
        wrong << "#{kind} has more than ten pictures" if numbers.values.max > 10
        wrong << "#{kind} has no pictures, or not the same number in every language: #{numbers}" if numbers.values.min.zero? || numbers.values.uniq.size > 1
        puts "#{platform}: #{numbers.values.max} pictures for #{kind} in every language"
      end
    end
    WIDE_PICTURES.each do |name, (_, size)|
      path = File.join(WIDE, name)
      wrong << (File.exist?(path) ? "#{short(path)} is not #{size.join(" x ")}" : "#{short(path)} is missing") unless FastImage.size(path) == size
      wrong << "#{short(path)} can be seen through" if File.exist?(path) && name.end_with?(".png") && seen_through?(path)
    end
    stop!(wrong)
  end

  # Kind 4 and 6 of a PNG have a channel for that.
  def seen_through?(path)
    [4, 6].include?(File.binread(path, 1, 25).ord)
  end

  def check_films!(platforms)
    wrong = []
    platforms.each do |platform|
      PLATFORMS[platform][:films].each do |kind, size|
        paths = locales.map { |locale| film(platform, locale, kind) }
        missing = paths.reject { |path| File.exist?(path) }
        wrong.concat(missing.map { |path| "#{short(path)} is missing" })
        wrong.concat((paths - missing).filter_map { |path| film_trouble(path, size) })
        puts "#{platform}: a film for #{kind} in every language" if missing.empty?
      end
    end
    stop!(wrong)
  end

  def film(platform, locale, kind)
    File.join(FILMS, platform, locale, "#{kind.downcase}.mp4")
  end

  # What Apple wants: https://developer.apple.com/help/app-store-connect/reference/app-preview-specifications
  def film_trouble(path, size)
    output, status = Open3.capture2("ffprobe", "-v", "error", "-show_streams", "-show_format", "-of", "json", path)
    return "#{short(path)} cannot be read" unless status.success?
    facts = JSON.parse(output)
    video, audio = %w[video audio].map { |kind| facts["streams"].find { |stream| stream["codec_type"] == kind } }
    seconds = facts.dig("format", "duration").to_f
    trouble = []
    trouble << "#{seconds.round(1)} seconds instead of 15 to 30" unless (15.0..30.0).cover?(seconds)
    trouble << "#{video&.values_at("width", "height")&.join(" x ")} instead of #{size.join(" x ")}" unless video&.values_at("width", "height") == size
    trouble << "not H.264" unless video && video["codec_name"] == "h264"
    trouble << "more than 30 pictures in a second" if video && video["r_frame_rate"].to_r > 30
    trouble << "no sound in stereo" unless audio && audio["channels"] == 2
    trouble << "more than 500 MB" if File.size(path) > 500 * 1024 * 1024
    "#{short(path)}: #{trouble.join(", ")}" unless trouble.empty?
  rescue Errno::ENOENT
    raise "This needs ffprobe: brew install ffmpeg"
  end

  def stop!(wrong)
    wrong = wrong.compact
    FastlaneCore::UI.user_error!("#{wrong.size} things to put right first:\n#{wrong.join("\n")}") unless wrong.empty?
  end

  def short(path)
    path.delete_prefix("#{HERE}/")
  end

  # MARK: App Store Connect

  # Whom Apple may ask is not for everybody to see, so it is not in the repository.
  def review
    names = { first_name: "REVIEW_FIRST_NAME", last_name: "REVIEW_LAST_NAME", phone_number: "REVIEW_PHONE", email_address: "REVIEW_EMAIL" }
    missing = names.values.select { |name| ENV[name].to_s.empty? }
    FastlaneCore::UI.user_error!("Write #{missing.join(", ")} into fastlane/.env, see .env.example") unless missing.empty?
    names.transform_values { |name| ENV.fetch(name) }.merge(notes: File.read(File.join(HERE, "review_notes.txt")), demo_user: "", demo_password: "")
  end

  def wide_pictures
    locales.product(WIDE_PICTURES.to_a).map do |locale, (name, (place, _))|
      { locale: locale, path: File.join(WIDE, name), placement_type: place, placement_group: "DEFAULT_PROFILE" }
    end
  end

  def app
    @app ||= begin
      key = ENV["APP_STORE_CONNECT_API_KEY_PATH"]
      if key
        Spaceship::ConnectAPI.token = Spaceship::ConnectAPI::Token.from_json_file(key)
      else
        Spaceship::ConnectAPI.login(CredentialsManager::AppfileConfig.try_fetch_value(:apple_id), nil, use_portal: false, use_tunes: true, tunes_team_id: ENV["FASTLANE_ITC_TEAM_ID"])
      end
      name = CredentialsManager::AppfileConfig.try_fetch_value(:app_identifier)
      Spaceship::ConnectAPI::App.find(name) || FastlaneCore::UI.user_error!("App Store Connect has no app #{name} yet")
    end
  end

  # The version that can still be changed. This never makes one: `texts` does that.
  def draft(platform)
    app.get_edit_app_store_version(platform: Spaceship::ConnectAPI::Platform.map(platform))
  end

  def draft!(platform, version)
    draft = draft(platform)
    FastlaneCore::UI.user_error!("There is no version #{version} for #{platform} that can be changed. Send the texts first.") unless draft&.version_string == version
    draft
  end

  def look(platforms, version)
    puts "#{app.name}, #{app.bundle_id}"
    platforms.each do |platform|
      draft = draft(platform)
      next puts("#{platform}: no version that can be changed") unless draft
      puts "#{platform}: #{draft.version_string}, #{draft.app_version_state}#{" (here it is #{version})" unless draft.version_string == version}"
      draft.get_app_store_version_localizations.sort_by(&:locale).each do |page|
        pictures = page.get_app_screenshot_sets.sum { |set| (set.app_screenshots || []).size }
        films = page.get_app_preview_sets.sum { |set| (set.app_previews || []).size }
        puts "  #{page.locale}: #{page.description.to_s.length} characters, #{pictures} pictures, #{films} films"
      end
    end
  end

  # MARK: Films

  def send_films!(platforms, version)
    drafts = platforms.to_h { |platform| [platform, draft!(platform, version)] }
    drafts.each { |platform, draft| send_films(platform, draft) }
    wait_for_films!(drafts)
  end

  # A film that is there already stays. Apple shows its picture at five seconds, and the films are made for that.
  def send_films(platform, draft)
    pages = draft.get_app_store_version_localizations.to_h { |page| [page.locale, page] }
    missing = locales - pages.keys
    FastlaneCore::UI.user_error!("#{platform} has no #{missing.join(", ")} yet. Send the texts first.") unless missing.empty?
    jobs = FastlaneCore::QueueWorker.new do |set, path|
      set.upload_preview(path: path, wait_for_processing: false)
      puts "Sent #{short(path)}"
    end
    locales.each do |locale|
      sets = pages[locale].get_app_preview_sets
      PLATFORMS[platform][:films].each_key do |kind|
        path, set = film(platform, locale, kind), sets.find { |set| set.preview_type == kind }
        there = (set&.app_previews || [])
        next if there.map(&:source_file_checksum) == [Digest::MD5.file(path).hexdigest]
        there.each(&:delete!)
        jobs.enqueue([set || pages[locale].create_app_preview_set(attributes: { previewType: kind }), path])
      end
    end
    jobs.start
  end

  # Apple looks at the films for a while after they have come, and only then says if something is wrong with one.
  def wait_for_films!(drafts, minutes: 30, every: 30)
    last = Time.now + minutes * 60
    loop do
      states = drafts.flat_map do |platform, draft|
        draft.get_app_store_version_localizations.flat_map do |page|
          page.get_app_preview_sets.flat_map { |set| (set.app_previews || []).map { |film| ["#{platform}/#{page.locale}/#{set.preview_type}", *state(film)] } }
        end
      end
      refused = states.select { |_, state, _| state == "FAILED" }
      FastlaneCore::UI.user_error!("Apple refuses #{refused.map { |name, _, why| "#{name}: #{why}" }.join("; ")}") unless refused.empty?
      waiting = states.reject { |_, state, _| state == "COMPLETE" }
      return puts("Apple has worked through all #{states.size} films.") if waiting.empty?
      FastlaneCore::UI.user_error!("Apple is not done with #{waiting.map(&:first).join(", ")}. Run this again later, it sends nothing twice.") if Time.now >= last
      puts "Apple is working on #{waiting.size} of #{states.size} films."
      sleep(every)
    end
  end

  # fastlane leaves out videoDeliveryState, and the other one only says that the file has come.
  def state(film)
    facts = Spaceship::ConnectAPI.get_app_preview(app_preview_id: film.id).body.dig("data", "attributes")
    failed = facts.values_at("assetDeliveryState", "videoDeliveryState").compact.find { |state| state["state"] == "FAILED" }
    failed ? ["FAILED", failed["errors"]] : [facts.dig("videoDeliveryState", "state"), nil]
  end

  # MARK: The purchase

  def purchase
    @purchase ||= JSON.parse(File.read(PURCHASE))
  end

  # fastlane knows nothing about purchases. Its price and family sharing are set in App Store Connect, since they cost somebody money or
  # cannot be taken back.
  def send_purchase!
    store = (app && Spaceship::ConnectAPI.client.tunes_request_client)
    found = store.get("v1/apps/#{app.id}/inAppPurchasesV2", { filter: { productId: purchase["product"] } }).body["data"].first
    FastlaneCore::UI.user_error!("App Store Connect has no purchase #{purchase["product"]} yet") unless found
    there = store.get("v2/inAppPurchases/#{found["id"]}/inAppPurchaseLocalizations", { limit: 50 }).body["data"].to_h { |page| [page["attributes"]["locale"], page] }
    purchase["texts"].each do |locale, (name, description)|
      texts, page = { name: name, description: description }, there[locale]
      if page.nil?
        mine = { inAppPurchaseV2: { data: { type: "inAppPurchases", id: found["id"] } } }
        store.post("v1/inAppPurchaseLocalizations", { data: { type: "inAppPurchaseLocalizations", attributes: texts.merge(locale: locale), relationships: mine } })
      elsif page["attributes"].values_at("name", "description") != [name, description]
        store.patch("v1/inAppPurchaseLocalizations/#{page["id"]}", { data: { type: "inAppPurchaseLocalizations", id: page["id"], attributes: texts } })
      end
    end
    store.patch("v2/inAppPurchases/#{found["id"]}", { data: { type: "inAppPurchases", id: found["id"], attributes: { reviewNote: purchase["note"] } } })
    puts "The purchase has its names and descriptions in #{purchase["texts"].size} languages."
  end
end
