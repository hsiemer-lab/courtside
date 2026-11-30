import Foundation

// Raw response types of API-Basketball (api-sports.io). Internal to the adapter.

struct APIBEnvelope<Response: Decodable>: Decodable {
    let errors: APIBErrors
    let response: Response
}

/// `errors` is `[]` when empty and an object like `{"plan": "..."}` otherwise.
struct APIBErrors: Decodable {
    let messages: [String]

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let dict = try? container.decode([String: String].self) {
            messages = dict.keys.sorted().compactMap { dict[$0] }
        } else if let list = try? container.decode([String].self) {
            messages = list
        } else {
            messages = []
        }
    }
}

/// Decodes a value that the API sometimes sends as string and sometimes as number.
struct APIBFlexibleString: Decodable {
    let value: String?

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            value = nil
        } else if let string = try? container.decode(String.self) {
            value = string
        } else if let int = try? container.decode(Int.self) {
            value = String(int)
        } else {
            value = nil
        }
    }
}

struct APIBGame: Decodable {
    struct Status: Decodable {
        let short: String
        let timer: APIBFlexibleString?
    }

    struct League: Decodable {
        let id: Int
        let season: APIBFlexibleString?
    }

    struct Team: Decodable {
        let id: Int
        let name: String
    }

    struct Teams: Decodable {
        let home: Team
        let away: Team
    }

    struct Score: Decodable {
        let quarter1: Int?
        let quarter2: Int?
        let quarter3: Int?
        let quarter4: Int?
        let overTime: Int?
        let total: Int?

        enum CodingKeys: String, CodingKey {
            case quarter1 = "quarter_1"
            case quarter2 = "quarter_2"
            case quarter3 = "quarter_3"
            case quarter4 = "quarter_4"
            case overTime = "over_time"
            case total
        }
    }

    struct Scores: Decodable {
        let home: Score
        let away: Score
    }

    let id: Int
    let timestamp: Int
    let week: APIBFlexibleString?
    let venue: String?
    let status: Status
    let league: League
    let teams: Teams
    let scores: Scores
}

struct APIBStanding: Decodable {
    struct Team: Decodable {
        let id: Int
        let name: String
    }

    struct Record: Decodable {
        let total: Int?
    }

    struct Games: Decodable {
        let played: Int?
        let win: Record
        let lose: Record
    }

    struct Points: Decodable {
        let `for`: Int?
        let against: Int?
    }

    let position: Int
    let stage: String?
    let team: Team
    let games: Games
    let points: Points
}
