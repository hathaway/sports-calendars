require 'google/apis/calendar_v3'
require 'googleauth'
require 'time'
require 'tzinfo'

class GoogleCalendarClient
  SCOPE = [Google::Apis::CalendarV3::AUTH_CALENDAR]
  
  def initialize(application_name = 'College Football Calendar Sync')
    @application_name = application_name
    @service = Google::Apis::CalendarV3::CalendarService.new
    @service.client_options.application_name = @application_name
    @service.authorization = authorize
  end
  
  def create_or_update_event(calendar_id, game, existing_event_id = nil)
    event = build_event_from_game(game)
    
    # Skip if event couldn't be built (invalid data)
    return nil if event.nil?
    
    # Debug logging
    if ENV['DEBUG']
      puts "Creating event with data:"
      puts "  Title: #{event.summary}"
      puts "  Start: #{event.start.date_time}"
      puts "  End: #{event.end.date_time}"
      puts "  Location: #{event.location}"
      puts "  Description length: #{event.description&.length || 0}"
    end
    
    if existing_event_id
      # Update existing event
      @service.update_event(calendar_id, existing_event_id, event)
      puts "Updated event: #{event.summary}"
    else
      # Create new event
      result = @service.insert_event(calendar_id, event)
      puts "Created event: #{event.summary}"
      result.id
    end
  rescue Google::Apis::Error => e
    if e.message.include?("insufficient authentication scopes") || e.message.include?("PERMISSION_DENIED")
      puts "❌ Insufficient authentication scopes for Google Calendar"
      puts "Please run: gcloud auth application-default revoke"
      puts "Then run: gcloud auth application-default login --scopes=https://www.googleapis.com/auth/cloud-platform,https://www.googleapis.com/auth/calendar"
      exit 1
    else
      puts "❌ Error creating/updating event: #{e.message}"
      puts "   Game: #{game[:teams]&.map { |t| t[:name] }&.join(' vs ') || 'Unknown teams'}"
      puts "   Event title: #{event&.summary || 'N/A'}"
      puts "   Start time: #{event&.start&.date_time || 'N/A'}"
      
      # Check for specific error types
      if e.message.include?("Rate Limit Exceeded") || e.message.include?("quotaExceeded")
        puts "   ⏸️  Rate limit hit, waiting 60 seconds..."
        sleep(60)
        return create_or_update_event(calendar_id, game, existing_event_id) # Retry once
      elsif e.message.include?("duplicate") || e.message.include?("already exists")
        puts "   ℹ️  Event may already exist, continuing..."
        return nil
      end
      
      if ENV['DEBUG']
        puts "   Full error details: #{e.inspect}"
      end
      nil
    end
  end
  
  def delete_event(calendar_id, event_id)
    @service.delete_event(calendar_id, event_id)
    puts "Deleted event with ID: #{event_id}"
  rescue Google::Apis::Error => e
    puts "Error deleting event: #{e.message}"
  end
  
  def list_events(calendar_id, time_min = nil, time_max = nil, q = nil)
    now = Time.now
    time_min ||= Time.new(now.year, 1, 1).iso8601
    time_max ||= Time.new(now.year, 12, 31, 23, 59, 59).iso8601
    
    events = @service.list_events(
      calendar_id,
      max_results: 2500,
      single_events: true,
      order_by: 'startTime',
      time_min: time_min,
      time_max: time_max,
      q: q
    )
    
    events.items || []
  rescue Google::Apis::Error => e
    if e.message.include?("insufficient authentication scopes") || e.message.include?("PERMISSION_DENIED")
      puts "❌ Insufficient authentication scopes for Google Calendar"
      puts "Please run: gcloud auth application-default revoke"
      puts "Then run: gcloud auth application-default login --scopes=https://www.googleapis.com/auth/cloud-platform,https://www.googleapis.com/auth/calendar"
      exit 1
    else
      puts "Error listing events: #{e.message}"
      []
    end
  end
  
  def find_existing_event(calendar_id, game)
    # Search for existing events with the game ID in the description
    events = list_events(calendar_id, q: "ESPN Game ID: #{game[:id]}")
    events.find { |event| event.description&.include?("ESPN Game ID: #{game[:id]}") }
  end
  
  private
  
  def authorize
    # Use Application Default Credentials with Calendar scopes
    # This will automatically find credentials from:
    # 1. GOOGLE_APPLICATION_CREDENTIALS environment variable
    # 2. gcloud SDK default credentials
    # 3. Google Cloud metadata server (if running on GCP)
    Google::Auth.get_application_default(SCOPE)
  rescue => e
    puts "❌ Failed to load Application Default Credentials: #{e.message}"
    puts ""
    if e.message.include?("insufficient authentication scopes") || e.message.include?("PERMISSION_DENIED")
      puts "This appears to be a scope issue. To fix this:"
      puts "1. Clear existing credentials: gcloud auth application-default revoke"
      puts "2. Re-authenticate with Calendar scopes:"
      puts "   gcloud auth application-default login --scopes=https://www.googleapis.com/auth/cloud-platform,https://www.googleapis.com/auth/calendar"
      puts ""
    else
      puts "To set up Application Default Credentials:"
      puts "1. Install gcloud CLI: https://cloud.google.com/sdk/docs/install"
      puts "2. Run: gcloud auth application-default login --scopes=https://www.googleapis.com/auth/cloud-platform,https://www.googleapis.com/auth/calendar"
      puts ""
      puts "Or set GOOGLE_APPLICATION_CREDENTIALS environment variable to point to your service account key file."
    end
    raise e
  end
  
  def build_event_from_game(game)
    event = Google::Apis::CalendarV3::Event.new
    
    # Build event title (validate length)
    title = build_event_title(game)
    event.summary = title.length > 1000 ? title[0, 997] + "..." : title
    
    # Set location (validate length)
    location = build_location(game[:venue])
    event.location = location.length > 1000 ? location[0, 997] + "..." : location
    
    # Set date and time with validation
    begin
      start_time = convert_to_eastern_time(game[:date])
      end_time = start_time + (3.5 * 60 * 60) # 3.5 hours in seconds
      
      # Validate times are not nil and are in the future relative to a reasonable date
      if start_time.nil? || start_time.year < 2020 || start_time.year > 2030
        puts "⚠️  Warning: Invalid start time for game, skipping: #{game[:date]}"
        return nil
      end
      
      event.start = Google::Apis::CalendarV3::EventDateTime.new(
        date_time: start_time.iso8601,
        time_zone: 'America/New_York'
      )
      
      event.end = Google::Apis::CalendarV3::EventDateTime.new(
        date_time: end_time.iso8601,
        time_zone: 'America/New_York'
      )
    rescue => e
      puts "⚠️  Warning: Error parsing date '#{game[:date]}', skipping game: #{e.message}"
      return nil
    end
    
    # Set description/notes (validate length)
    description = build_description(game)
    event.description = description.length > 8000 ? description[0, 7997] + "..." : description
    
    # Set color (remove this as it might cause issues)
    # event.color_id = '5' # Yellow for football games
    
    event
  end
  
  def build_event_title(game)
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
  
  def build_location(venue)
    return "TBD" unless venue
    
    location = venue[:name] || "Unknown Venue"
    if venue[:city] && venue[:state]
      location += ", #{venue[:city]}, #{venue[:state]}"
    end
    
    location
  end
  
  def build_description(game)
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
    
    # Add unique identifier for tracking
    description << ""
    description << "ESPN Game ID: #{game[:id]}"
    
    description.join("\n")
  end
  
  def convert_to_eastern_time(date_string)
    # Parse ISO 8601 date and convert to Eastern Time
    utc_time = Time.parse(date_string).utc
    
    # Convert to Eastern Time
    tz = TZInfo::Timezone.get('America/New_York')
    tz.utc_to_local(utc_time)
  end
end