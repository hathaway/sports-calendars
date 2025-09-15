#!/usr/bin/env ruby

require 'dotenv/load'
require 'yaml'
require 'set'
require_relative 'lib/espn_client'
require_relative 'lib/google_calendar_client'
require_relative 'lib/calendar_sync'

class CollegeFootballSync
  def initialize(config_file = 'config.yaml')
    @config = YAML.load_file(config_file)
    validate_config

    puts "College Football Calendar Sync v1.0"
    puts "==================================="
  end

  def run
    begin
      # Initialize clients
      puts "Initializing ESPN API client..."
      espn_client = ESPNClient.new

      puts "Initializing Google Calendar client..."
      google_client = GoogleCalendarClient.new(
        @config['google_calendar']['application_name']
      )

      # Fetch all games for the season
      puts "Fetching college football games from ESPN..."
      total_weeks = @config['espn_api']['weeks'] || 16
      games = espn_client.fetch_all_weeks(total_weeks)

      if games.empty?
        puts "No games found. Exiting."
        return
      end

      puts "Found #{games.length} total games across #{total_weeks} weeks"

      # Initialize sync manager
      sync_manager = CalendarSync.new(google_client, @config)

      # Sync all calendars
      sync_manager.sync_all_calendars(games)

      puts "\n✅ Synchronization completed successfully!"
      puts "📅 Updated calendars:"

      # Print summary
      print_sync_summary(games)

    rescue => e
      puts "❌ Error during synchronization: #{e.message}"
      puts e.backtrace.first(5).join("\n") if ENV['DEBUG']
      exit 1
    end
  end

  def dry_run
    puts "🔍 DRY RUN MODE - No changes will be made to calendars"
    puts "=" * 50

    begin
      espn_client = ESPNClient.new

      puts "Fetching sample week of games..."
      games = espn_client.fetch_games_for_week(1) # Just fetch week 1 for preview

      if games.empty?
        puts "No games found for week 1."
        return
      end

      puts "Found #{games.length} games in week 1:"
      puts

      # Show examples of what would be created
      show_game_examples(games)

    rescue => e
      puts "❌ Error during dry run: #{e.message}"
      puts e.backtrace.first(5).join("\n")# if ENV['DEBUG']
      exit 1
    end
  end

  private

  def validate_config
    required_keys = [
      'calendars',
      'google_calendar',
      'espn_api'
    ]

    required_keys.each do |key|
      unless @config[key]
        puts "❌ Missing required configuration: #{key}"
        exit 1
      end
    end

    puts "✅ Configuration validated"
  end

  def print_sync_summary(games)
    game_filter = GameFilter.new
    categorized = game_filter.categorize_games(games)

    puts "   • Top 25 Games: #{categorized[:top_25_games].length} events"
    puts "   • Top 25 Matchups: #{categorized[:top_25_matchups].length} events"
  end

  def show_game_examples(games)
    game_filter = GameFilter.new

    # Show top 25 games
    top_25_games = game_filter.top_25_games(games)
    if top_25_games.any?
      puts "📋 TOP 25 GAMES (#{top_25_games.length} games):"
      show_sample_games(top_25_games.first(3))
      puts
    end

    # Show top 25 matchups
    matchups = game_filter.top_25_matchups(games)
    if matchups.any?
      puts "🔥 TOP 25 MATCHUPS (#{matchups.length} games):"
      show_sample_games(matchups.first(2))
      puts
    end


  end

  def show_sample_games(games)
    games.each do |game|
      away_team = game[:teams].find { |t| t[:home_away] == 'away' }
      home_team = game[:teams].find { |t| t[:home_away] == 'home' }

      title = "🏈 "
      title += "(#{away_team[:ranking]}) " if away_team[:ranking]
      title += "#{away_team[:name]} vs "
      title += "(#{home_team[:ranking]}) " if home_team[:ranking]
      title += home_team[:name]

      puts "   #{title}"
      puts "   📅 #{Time.parse(game[:date]).strftime('%a, %b %d at %I:%M %p')}"
      puts "   📍 #{game[:venue][:name] if game[:venue]}"
      puts "   📺 #{game[:broadcast][:network] if game[:broadcast]}"
      puts
    end
  end
end

# Main execution
if __FILE__ == $0
  if ARGV.include?('--dry-run')
    CollegeFootballSync.new.dry_run
  elsif ARGV.include?('--help')
    puts "College Football Calendar Sync"
    puts "Usage:"
    puts "  ruby college_football_sync.rb          # Run full sync"
    puts "  ruby college_football_sync.rb --dry-run # Preview what would be synced"
    puts "  ruby college_football_sync.rb --help   # Show this help"
    puts
    puts "Configuration:"
    puts "  Edit config.yaml to set up your calendar IDs and team preferences"
    puts "  Place your Google OAuth credentials in credentials.json"
  else
    CollegeFootballSync.new.run
  end
end
