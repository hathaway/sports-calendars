require_relative 'google_calendar_client'
require_relative 'game_filter'

class CalendarSync
  def initialize(google_client, config)
    @google_client = google_client
    @config = config
    @game_filter = GameFilter.new
  end
  
  def sync_all_calendars(games)
    puts "Starting calendar synchronization..."
    
    # Categorize games
    categorized_games = @game_filter.categorize_games(games)
    
    # Sync top 25 games calendar
    sync_calendar(
      @config['calendars']['top_25_games']['calendar_id'],
      categorized_games[:top_25_games],
      'Top 25 Games'
    )
    
    # Sync top 25 matchups calendar
    sync_calendar(
      @config['calendars']['top_25_matchups']['calendar_id'],
      categorized_games[:top_25_matchups],
      'Top 25 Matchups'
    )
    
    puts "Calendar synchronization complete!"
  end
  
  private
  
  def sync_calendar(calendar_id, games, calendar_name)
    puts "\nSyncing #{calendar_name} (#{games.length} games)..."
    
    # Get existing events from calendar
    existing_events = @google_client.list_events(calendar_id)
    existing_game_ids = extract_game_ids_from_events(existing_events)
    
    # Track which games we've processed
    processed_game_ids = Set.new
    
    # Process each game
    games.each do |game|
      game_id = game[:id]
      processed_game_ids.add(game_id)
      
      existing_event = find_event_by_game_id(existing_events, game_id)
      
      if existing_event
        # Update existing event if needed
        if event_needs_update?(existing_event, game)
          result = @google_client.create_or_update_event(calendar_id, game, existing_event.id)
          sleep(0.1) if result # Small delay after successful API call
        else
          puts "Event up to date: #{existing_event.summary}"
        end
      else
        # Create new event
        result = @google_client.create_or_update_event(calendar_id, game)
        sleep(0.1) if result # Small delay after successful API call
      end
    end
    
    # Remove events that are no longer in the current game set
    cleanup_old_events(calendar_id, existing_events, processed_game_ids)
    
    puts "#{calendar_name} sync complete"
  end
  
  def extract_game_ids_from_events(events)
    events.map do |event|
      if event.description && event.description.match(/ESPN Game ID: (\d+)/)
        $1
      else
        nil
      end
    end.compact
  end
  
  def find_event_by_game_id(events, game_id)
    events.find do |event|
      event.description&.include?("ESPN Game ID: #{game_id}")
    end
  end
  
  def event_needs_update?(existing_event, game)
    # Check if the title needs updating (e.g., score changes)
    expected_title = build_expected_title(game)
    
    # Check if title is different
    return true if existing_event.summary != expected_title
    
    # Check if description content has changed
    expected_description = build_expected_description(game)
    return true if significant_description_changes?(existing_event.description, expected_description)
    
    # Check if game status changed
    return true if game_status_changed?(existing_event, game)
    
    false
  end
  
  def build_expected_title(game)
    title = "🏈 "
    
    away_team = game[:teams].find { |t| t[:home_away] == 'away' }
    home_team = game[:teams].find { |t| t[:home_away] == 'home' }
    
    # Add rankings if present
    if away_team[:ranking]
      title += "(#{away_team[:ranking]}) "
    end
    title += away_team[:name]
    
    # Add score if game is completed
    if game[:status][:completed] && away_team[:score] > 0
      title += " #{away_team[:score]}"
    end
    
    title += " vs "
    
    if home_team[:ranking]
      title += "(#{home_team[:ranking]}) "
    end
    title += home_team[:name]
    
    # Add home team score if completed
    if game[:status][:completed] && home_team[:score] > 0
      title += " #{home_team[:score]}"
    end
    
    title
  end
  
  def build_expected_description(game)
    description = []
    
    # TV Information
    if game[:broadcast] && game[:broadcast][:network]
      description << "TV: #{game[:broadcast][:network]}"
    end
    
    # Betting lines
    if game[:odds]
      if game[:odds][:spread]
        description << "Spread: #{game[:odds][:spread]}"
      end
      if game[:odds][:over_under]
        description << "Over/under: #{game[:odds][:over_under]}"
      end
    end
    
    # Weather
    if game[:weather]
      weather_text = ""
      weather_text += game[:weather][:description] if game[:weather][:description]
      weather_text += ", #{game[:weather][:temperature]}º" if game[:weather][:temperature]
      description << "Weather: #{weather_text}" if weather_text.length > 0
    end
    
    # Game status
    if game[:status] && game[:status][:detail]
      description << "Status: #{game[:status][:detail]}"
    end
    
    description.join("\n")
  end
  
  def significant_description_changes?(existing_description, expected_description)
    # Remove the ESPN Game ID line from existing description for comparison
    existing_clean = existing_description&.split("\n")&.reject { |line| line.include?("ESPN Game ID:") }&.join("\n") || ""
    
    existing_clean.strip != expected_description.strip
  end
  
  def game_status_changed?(existing_event, game)
    # This is a simple check - you could make it more sophisticated
    # by parsing the existing event description and comparing status
    existing_description = existing_event.description || ""
    
    if game[:status] && game[:status][:completed]
      # If game is completed, check if scores are in the title
      !existing_event.summary.match(/\d+/)
    else
      false
    end
  end
  
  def cleanup_old_events(calendar_id, existing_events, processed_game_ids)
    events_to_delete = existing_events.select do |event|
      if event.description && event.description.match(/ESPN Game ID: (\d+)/)
        game_id = $1
        !processed_game_ids.include?(game_id)
      else
        false
      end
    end
    
    events_to_delete.each do |event|
      puts "Removing outdated event: #{event.summary}"
      @google_client.delete_event(calendar_id, event.id)
    end
    
    if events_to_delete.any?
      puts "Removed #{events_to_delete.length} outdated events"
    end
  end
end