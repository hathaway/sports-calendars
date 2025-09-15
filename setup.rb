#!/usr/bin/env ruby

require 'dotenv/load'
require 'yaml'

class Setup
  def run
    puts "College Football Calendar Sync - Setup"
    puts "======================================"
    puts
    
    check_dependencies
    setup_google_auth
    setup_calendar_ids
    test_connection
    
    puts "🎉 Setup complete! You can now run:"
    puts "   ruby college_football_sync.rb --dry-run   # Test the setup"
    puts "   ruby college_football_sync.rb             # Run full sync"
  end
  
  private
  
  def check_dependencies
    puts "1. Checking dependencies..."
    
    missing_gems = []
    required_gems = [
      'google-apis-calendar_v3',
      'googleauth',
      'dotenv',
      'tzinfo',
      'tzinfo-data'
    ]
    
    required_gems.each do |gem_name|
      begin
        require gem_name.gsub('-', '/')
      rescue LoadError
        missing_gems << gem_name
      end
    end
    
    if missing_gems.any?
      puts "❌ Missing required gems. Please run:"
      puts "   bundle install"
      puts
      puts "If you don't have bundler, first run:"
      puts "   gem install bundler"
      exit 1
    end
    
    puts "✅ All dependencies found"
    puts
  end
  
  def setup_google_auth
    puts "2. Setting up Google Calendar authentication..."
    
    puts "This script uses Google's Application Default Credentials (ADC)."
    puts "You have two options:"
    puts
    puts "Option 1: Use your personal Google account (recommended for testing)"
    puts "  1. Install gcloud CLI: https://cloud.google.com/sdk/docs/install"
    puts "  2. Run: gcloud auth application-default login"
    puts "  3. Follow the browser authentication flow"
    puts
    puts "Option 2: Use a service account (recommended for production)"
    puts "  1. Create a service account in Google Cloud Console"
    puts "  2. Download the JSON key file"
    puts "  3. Set environment variable: GOOGLE_APPLICATION_CREDENTIALS=/path/to/key.json"
    puts
    
    # Check if ADC is already configured
    begin
      require 'googleauth'
      Google::Auth.get_application_default([
        'https://www.googleapis.com/auth/calendar'
      ])
      puts "✅ Application Default Credentials are already configured"
    rescue => e
      puts "❌ Application Default Credentials not found"
      puts "Please set up authentication using one of the options above."
      puts
      print "Press Enter after setting up authentication..."
      begin
        gets
      rescue
        puts "Skipping interactive confirmation (running in non-interactive mode)"
      end
    end
    
    puts
  end
  
  def setup_calendar_ids
    puts "3. Setting up calendar IDs..."
    
    config = YAML.load_file('config.yaml')
    
    puts "You need to create the following calendars in Google Calendar:"
    puts "• Top 25 Games calendar"
    puts "• Top 25 Matchups calendar" 
    puts
    puts "After creating each calendar:"
    puts "1. Go to Calendar Settings"
    puts "2. Copy the Calendar ID (looks like: abcd1234@group.calendar.google.com)"
    puts "3. Update config.yaml with the correct calendar IDs"
    puts
    
    puts "Current configuration:"
    puts "• Top 25 Games: #{config['calendars']['top_25_games']['calendar_id']}"
    puts "• Top 25 Matchups: #{config['calendars']['top_25_matchups']['calendar_id']}"
    
    puts
    print "Have you updated config.yaml with your real calendar IDs? (y/n): "
    begin
      answer = gets&.chomp&.downcase || 'y'
      
      if answer != 'y' && answer != 'yes'
        puts "Please update config.yaml with your calendar IDs and run setup again."
        exit 1
      end
    rescue
      puts "Skipping interactive confirmation (running in non-interactive mode)"
    end
    
    puts "✅ Calendar IDs configured"
    puts
  end
  
  def test_connection
    puts "4. Testing Google Calendar connection..."
    
    begin
      require_relative 'lib/google_calendar_client'
      
      client = GoogleCalendarClient.new('College Football Calendar Sync')
      
      puts "✅ Successfully connected to Google Calendar"
      puts "   Application Default Credentials are working correctly"
      
    rescue => e
      puts "❌ Failed to connect to Google Calendar: #{e.message}"
      puts "Please check your authentication setup and try again."
      exit 1
    end
    
    puts
  end
end

if __FILE__ == $0
  Setup.new.run
end