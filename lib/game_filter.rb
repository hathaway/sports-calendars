class GameFilter
  def initialize
  end
  
  # Filter games that have at least one top 25 team
  def top_25_games(games)
    games.select do |game|
      has_ranked_team?(game)
    end
  end
  
  # Filter games where both teams are ranked in top 25
  def top_25_matchups(games)
    games.select do |game|
      ranked_teams = game[:teams].select { |team| team[:ranking] && team[:ranking] <= 25 }
      ranked_teams.length == 2
    end
  end
  
  # Categorize all games into the different calendar types
  def categorize_games(games)
    {
      top_25_games: top_25_games(games),
      top_25_matchups: top_25_matchups(games)
    }
  end
  
  private
  
  def has_ranked_team?(game)
    game[:teams].any? { |team| team[:ranking] && team[:ranking] <= 25 }
  end
end