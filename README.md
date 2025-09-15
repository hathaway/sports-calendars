# College Football Calendar Sync

A Ruby script that automatically syncs college football games from ESPN's API to Google Calendar. Creates separate calendars for Top 25 games, Top 25 matchups, and specific team schedules.

## Features

- 🏈 **Top 25 Games**: Calendar with games featuring at least one ranked team
- 🔥 **Top 25 Matchups**: Calendar with games featuring two ranked teams  
- ⏱️ **Automatic Updates**: Updates scores, rankings, and game details as they change
- 🧹 **Smart Cleanup**: Removes outdated events when rankings change
- 📺 **Rich Details**: TV info, betting lines, weather, and venue details

## Setup

### 1. Install Dependencies

```bash
bundle install
```

If you don't have bundler:
```bash
gem install bundler
bundle install
```

### 2. Google Calendar API Setup

This script uses Google's Application Default Credentials (ADC). You have two options:

**Option 1: Personal Account (recommended for testing)**
1. Install [gcloud CLI](https://cloud.google.com/sdk/docs/install)
2. Run: `gcloud auth application-default login --scopes=https://www.googleapis.com/auth/cloud-platform,https://www.googleapis.com/auth/calendar`
3. Follow the browser authentication flow

**Option 2: Service Account (recommended for production)**
1. Go to [Google Cloud Console](https://console.cloud.google.com/)
2. Create a new project or select an existing one
3. Enable the Google Calendar API
4. Create a service account with Calendar access
5. Download the JSON key file
6. Set the path in your `.env` file: `GOOGLE_APPLICATION_CREDENTIALS=/path/to/key.json`

### 3. Create Google Calendars

Create the following calendars in your Google Calendar:
- "College Football Top 25 Games"
- "College Football Top 25 Matchups" 

For each calendar:
1. Go to Calendar Settings → Integration
2. Copy the Calendar ID (looks like: `abcd1234@group.calendar.google.com`)

### 4. Configure Environment Variables

Copy the `.env` file and customize it for your setup:

```bash
cp .env .env.local
```

Edit `.env.local` to set your service account path if using Option 2:

```bash
GOOGLE_APPLICATION_CREDENTIALS=/path/to/your/service-account-key.json
```

### 5. Configure Calendar IDs

Edit `config.yaml` and replace the placeholder calendar IDs with your real ones:

```yaml
calendars:
  top_25_games:
    calendar_id: "your-top25-games-calendar-id@group.calendar.google.com"
  top_25_matchups:
    calendar_id: "your-top25-matchups-calendar-id@group.calendar.google.com" 
```

### 6. Run Setup

```bash
ruby setup.rb
```

This will check dependencies, verify authentication, and test the Google Calendar connection.

## Usage

### Preview Mode (Recommended First Run)

```bash
ruby college_football_sync.rb --dry-run
```

This shows what events would be created without making any changes.

### Full Sync

```bash
ruby college_football_sync.rb
```

This fetches all games for the season (weeks 1-16) and updates your calendars.

### Help

```bash
ruby college_football_sync.rb --help
```

## Event Format

Events are created with this format:

**Title**: `🏈 (16) Texas A&M vs (8) Notre Dame` (includes rankings)  
**Location**: `Notre Dame Stadium, Notre Dame, IN`  
**Time**: Game start time in Eastern Time, 3.5 hour duration  
**Description**: 
```
TV: NBC, Peacock
Spread: ND -6.5  
Over/under: 49.5
Weather: Intermittent clouds, 72º
```

After games finish, scores are added to the title:  
`🏈 (16) Texas A&M 24 vs (8) Notre Dame 34`

## Configuration

### Customizing Calendar Names

Edit `config.yaml` to customize calendar names and descriptions:

```yaml
calendars:
  top_25_games:
    name: "My College Football Top 25 Games"
    description: "Games featuring at least one top 25 team"
```

### Customizing Settings

- **Weeks**: Change `espn_api.weeks` to fetch different number of weeks
- **Duration**: Change `event.duration_hours` for different game lengths
- **Timezone**: Change `event.timezone` for different time zones

## Scheduling

Set up a cron job to run the sync regularly:

```bash
# Run every 6 hours during football season
0 */6 * * * cd /path/to/college-football-sync && ruby college_football_sync.rb
```

Or use a task scheduler on Windows.

## Troubleshooting

### Authentication Issues
If you get authorization errors:
- For personal accounts: 
  1. Run `gcloud auth application-default revoke`
  2. Run `gcloud auth application-default login --scopes=https://www.googleapis.com/auth/cloud-platform,https://www.googleapis.com/auth/calendar`
- For service accounts: Verify the `GOOGLE_APPLICATION_CREDENTIALS` in your `.env` file is set to the correct path

### Missing Games
The script only pulls games from ESPN's Top 25 scoreboard feed, so only games with at least one ranked team will appear.

### Rate Limiting
The script includes delays between API calls to be respectful to ESPN's servers.

### Debug Mode
Set environment variable for more detailed error messages:
```bash
DEBUG=1 ruby college_football_sync.rb
```

## Files

- `college_football_sync.rb` - Main script
- `setup.rb` - Setup helper script  
- `config.yaml` - Configuration file
- `.env` - Environment variables template
- `Gemfile` - Ruby dependencies
- `lib/espn_client.rb` - ESPN API client
- `lib/google_calendar_client.rb` - Google Calendar integration
- `lib/game_filter.rb` - Game filtering logic
- `lib/calendar_sync.rb` - Calendar synchronization logic

## License

MIT License - Feel free to modify and distribute.