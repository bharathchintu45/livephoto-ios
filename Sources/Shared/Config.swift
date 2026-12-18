import Foundation

/// Public values only (CLAUDE.md rule 4), copied from Android `BridgeConfig`.
enum Config {
    static let apiBaseURL = URL(string: "https://api.livephoto.in")!
    static let supabaseURL = URL(string: "https://hvnjewnrrbkdvjlmemzq.supabase.co")!
    static let supabaseAnonKey = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Imh2bmpld25ycmJrZHZqbG1lbXpxIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTA0MDQ0MzcsImV4cCI6MjEwNTk4MDQzN30.OQnr3ErB99MU591hHa3kMP3B2_1lfUDGaAjg3mrM0YA"
}
