import Foundation
import Supabase

enum NEXOSupabase {
    static let client = SupabaseClient(
        supabaseURL: URL(string: "https://hobeobaomigyiinpudnc.supabase.co")!,
        supabaseKey: "sb_publishable_dMSI6r-FsjM1DR7WUylaAA_3wD57iXF"
    )
}
