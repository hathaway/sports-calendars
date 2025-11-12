require 'net/http'
require 'json'
require 'uri'
require 'openssl'

class ESPNClient
  BASE_URL = 'https://site.api.espn.com/apis/site/v2/sports/football/college-football/scoreboard'
  
  def initialize
    @base_uri = URI(BASE_URL)
  end
  
  def fetch_games_for_week(week)
    uri = URI("#{BASE_URL}?week=#{week}")
    
    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = true
    http.verify_mode = OpenSSL::SSL::VERIFY_PEER
    
    # Set up certificate store with default paths
    # This resolves CRL verification issues with OpenSSL 3.x
    store = OpenSSL::X509::Store.new
    store.set_default_paths
    http.cert_store = store
    
    request = Net::HTTP::Get.new(uri)
    request['User-Agent'] = 'College Football Calendar Sync/1.0'
    
    response = http.request(request)
    
    if response.code == '200'
      data = JSON.parse(response.body)
      parse_games(data)
    else
      puts "Error fetching week #{week}: #{response.code} #{response.message}"
      []
    end
  end
  
  def fetch_all_weeks(total_weeks = 16)
    all_games = []
    
    (1..total_weeks).each do |week|
      puts "Fetching week #{week}..."
      games = fetch_games_for_week(week)
      all_games.concat(games)
      sleep(0.5) # Be respectful to ESPN's servers
    end
    
    all_games
  end
  
  private
  
  def parse_games(data)
    games = []
    
    return games unless data['events']
    
    data['events'].each do |event|
      game = parse_game_event(event)
      games << game if game
    end
    
    games
  end
  
  def parse_game_event(event)
    return nil unless event['competitions'] && event['competitions'].any?
    
    competition = event['competitions'].first
    
    # Extract teams
    teams = parse_teams(competition['competitors'] || [])
    return nil if teams.length != 2
    
    # Extract game details
    game = {
      id: event['id'],
      date: event['date'],
      week: event['season']&.dig('week'),
      status: parse_status(competition['status']),
      venue: parse_venue(competition['venue']),
      broadcast: parse_broadcast(competition['broadcasts']),
      teams: teams,
      odds: parse_odds(competition['odds']),
      weather: parse_weather(competition['weather'])
    }
    
    game
  end
  
  def parse_teams(competitors)
    teams = []
    
    competitors.each do |competitor|
      team_info = competitor['team']
      next unless team_info
      
      team = {
        id: team_info['id'],
        name: team_info['displayName'],
        abbreviation: team_info['abbreviation'],
        logo: team_info['logo'],
        color: team_info['color'],
        home_away: competitor['homeAway'],
        winner: competitor['winner'] || false,
        score: competitor['score']&.to_i || 0,
        ranking: nil,
        record: parse_record(competitor['records'])
      }
      
      # Extract ranking
      if competitor['curatedRank'] && competitor['curatedRank']['current'] && competitor['curatedRank']['current'] <= 25
        team[:ranking] = competitor['curatedRank']['current']
      end
      
      teams << team
    end
    
    teams
  end
  
  def parse_status(status)
    return nil unless status
    
    {
      type: status['type']&.dig('name'),
      detail: status['type']&.dig('detail'),
      state: status['type']&.dig('state'),
      completed: status['type']&.dig('completed') || false,
      period: status['period'],
      display_clock: status['displayClock']
    }
  end
  
  def parse_venue(venue)
    return nil unless venue
    
    {
      name: venue['fullName'],
      city: venue['address']&.dig('city'),
      state: venue['address']&.dig('state')
    }
  end
  
  def parse_broadcast(broadcasts)
    return nil unless broadcasts && broadcasts.any?
    
    broadcast = broadcasts.first
    {
      network: broadcast['media']&.dig('shortName'),
      type: broadcast['type']&.dig('shortName')
    }
  end
  
  def parse_odds(odds_array)
    return nil unless odds_array && odds_array.any?
    
    odds = odds_array.first
    return nil unless odds['details']
    
    {
      spread: odds['details'],
      over_under: odds['overUnder']
    }
  end
  
  def parse_weather(weather)
    return nil unless weather
    
    {
      condition: weather['conditionId'],
      description: weather['shortPhrase'],
      temperature: weather['temperature']
    }
  end
  
  def parse_record(records)
    return nil unless records && records.any?
    
    overall_record = records.find { |r| r['type'] == 'total' }
    return nil unless overall_record
    
    "#{overall_record['wins']}-#{overall_record['losses']}"
  end
end