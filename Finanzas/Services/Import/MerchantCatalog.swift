import Foundation

/// Known merchants and generic keywords, shared by the normalizer (display name) and the categorizer.
enum MerchantCatalog {
    struct Merchant {
        let patterns: [String]
        let name: String
        let category: FinanceCategory
    }

    /// Order matters: more specific entries first (UBER EATS before UBER).
    static let merchants: [Merchant] = [
        Merchant(patterns: ["UBER EATS"], name: "Uber Eats", category: .eatingOut),
        Merchant(patterns: ["MERCADONA"], name: "Mercadona", category: .supermarket),
        Merchant(patterns: ["CARREFOUR"], name: "Carrefour", category: .supermarket),
        Merchant(patterns: ["LIDL"], name: "Lidl", category: .supermarket),
        Merchant(patterns: ["ALDI"], name: "Aldi", category: .supermarket),
        Merchant(patterns: ["SUPERMERCADOS DIA", "DIA", "DIA SUPERMERCADOS"], name: "Dia", category: .supermarket),
        Merchant(patterns: ["EROSKI"], name: "Eroski", category: .supermarket),
        Merchant(patterns: ["ALCAMPO"], name: "Alcampo", category: .supermarket),
        Merchant(patterns: ["CONSUM"], name: "Consum", category: .supermarket),
        Merchant(patterns: ["UBER"], name: "Uber", category: .transport),
        Merchant(patterns: ["CABIFY"], name: "Cabify", category: .transport),
        Merchant(patterns: ["BOLT"], name: "Bolt", category: .transport),
        Merchant(patterns: ["RENFE"], name: "Renfe", category: .transport),
        Merchant(patterns: ["REPSOL"], name: "Repsol", category: .transport),
        Merchant(patterns: ["CEPSA"], name: "Cepsa", category: .transport),
        Merchant(patterns: ["GALP"], name: "Galp", category: .transport),
        Merchant(patterns: ["SHELL"], name: "Shell", category: .transport),
        Merchant(patterns: ["BP"], name: "BP", category: .transport),
        Merchant(patterns: ["EMT"], name: "EMT", category: .transport),
        Merchant(patterns: ["NETFLIX"], name: "Netflix", category: .subscriptions),
        Merchant(patterns: ["SPOTIFY"], name: "Spotify", category: .subscriptions),
        Merchant(patterns: ["APPLE COM BILL", "ITUNES", "ICLOUD", "APPLE COM"], name: "Apple", category: .subscriptions),
        Merchant(patterns: ["DISNEY"], name: "Disney+", category: .subscriptions),
        Merchant(patterns: ["HBO"], name: "HBO Max", category: .subscriptions),
        Merchant(patterns: ["PRIME VIDEO"], name: "Prime Video", category: .subscriptions),
        Merchant(patterns: ["YOUTUBE"], name: "YouTube", category: .subscriptions),
        Merchant(patterns: ["ADOBE"], name: "Adobe", category: .subscriptions),
        Merchant(patterns: ["OPENAI", "CHATGPT"], name: "OpenAI", category: .subscriptions),
        Merchant(patterns: ["BEVEL"], name: "Bevel", category: .subscriptions),
        Merchant(patterns: ["DROPBOX"], name: "Dropbox", category: .subscriptions),
        Merchant(patterns: ["ZARA"], name: "Zara", category: .clothing),
        Merchant(patterns: ["MANGO"], name: "Mango", category: .clothing),
        Merchant(patterns: ["MASSIMO DUTTI"], name: "Massimo Dutti", category: .clothing),
        Merchant(patterns: ["BERSHKA"], name: "Bershka", category: .clothing),
        Merchant(patterns: ["PULL BEAR", "PULL AND BEAR"], name: "Pull&Bear", category: .clothing),
        Merchant(patterns: ["STRADIVARIUS"], name: "Stradivarius", category: .clothing),
        Merchant(patterns: ["UNIQLO"], name: "Uniqlo", category: .clothing),
        Merchant(patterns: ["H M"], name: "H&M", category: .clothing),
        Merchant(patterns: ["MCDONALD"], name: "McDonald's", category: .eatingOut),
        Merchant(patterns: ["BURGER KING"], name: "Burger King", category: .eatingOut),
        Merchant(patterns: ["GLOVO"], name: "Glovo", category: .eatingOut),
        Merchant(patterns: ["JUST EAT"], name: "Just Eat", category: .eatingOut),
        Merchant(patterns: ["DELIVEROO"], name: "Deliveroo", category: .eatingOut),
        Merchant(patterns: ["STARBUCKS"], name: "Starbucks", category: .eatingOut),
        Merchant(patterns: ["TELEPIZZA"], name: "Telepizza", category: .eatingOut),
        Merchant(patterns: ["KFC"], name: "KFC", category: .eatingOut),
        Merchant(patterns: ["AMAZON PRIME"], name: "Amazon Prime", category: .subscriptions),
        Merchant(patterns: ["AMAZON", "AMZN"], name: "Amazon", category: .shopping),
        Merchant(patterns: ["EL CORTE INGLES"], name: "El Corte Inglés", category: .shopping),
        Merchant(patterns: ["IKEA"], name: "IKEA", category: .shopping),
        Merchant(patterns: ["MEDIAMARKT", "MEDIA MARKT"], name: "MediaMarkt", category: .shopping),
        Merchant(patterns: ["PCCOMPONENTES"], name: "PcComponentes", category: .shopping),
        Merchant(patterns: ["ALIEXPRESS"], name: "AliExpress", category: .shopping),
        Merchant(patterns: ["ZALANDO"], name: "Zalando", category: .clothing),
        Merchant(patterns: ["DECATHLON"], name: "Decathlon", category: .shopping),
        Merchant(patterns: ["CINESA"], name: "Cinesa", category: .leisure),
        Merchant(patterns: ["YELMO"], name: "Yelmo", category: .leisure),
        Merchant(patterns: ["TICKETMASTER"], name: "Ticketmaster", category: .leisure),
        Merchant(patterns: ["STEAM"], name: "Steam", category: .leisure),
        Merchant(patterns: ["PLAYSTATION"], name: "PlayStation", category: .leisure),
        Merchant(patterns: ["BOOKING"], name: "Booking.com", category: .travel),
        Merchant(patterns: ["AIRBNB"], name: "Airbnb", category: .travel),
        Merchant(patterns: ["RYANAIR"], name: "Ryanair", category: .travel),
        Merchant(patterns: ["VUELING"], name: "Vueling", category: .travel),
        Merchant(patterns: ["IBERIA"], name: "Iberia", category: .travel),
        Merchant(patterns: ["IBERDROLA"], name: "Iberdrola", category: .housing),
        Merchant(patterns: ["ENDESA"], name: "Endesa", category: .housing),
        Merchant(patterns: ["NATURGY"], name: "Naturgy", category: .housing),
        Merchant(patterns: ["MOVISTAR"], name: "Movistar", category: .subscriptions),
        Merchant(patterns: ["VODAFONE"], name: "Vodafone", category: .subscriptions),
        Merchant(patterns: ["ORANGE"], name: "Orange", category: .subscriptions),
        Merchant(patterns: ["MAPFRE"], name: "Mapfre", category: .insurance),
        Merchant(patterns: ["AXA"], name: "AXA", category: .insurance),
        Merchant(patterns: ["ADESLAS"], name: "Adeslas", category: .insurance),
        Merchant(patterns: ["AGENCIA TRIBUTARIA", "AEAT"], name: "Agencia Tributaria", category: .taxes),
        Merchant(patterns: ["UDEMY"], name: "Udemy", category: .education),
        Merchant(patterns: ["HIPERCOR"], name: "Hipercor", category: .supermarket),
        Merchant(patterns: ["SUPERCOR"], name: "Supercor", category: .supermarket),
        Merchant(patterns: ["GADIS"], name: "Gadis", category: .supermarket),
        Merchant(patterns: ["CAPRABO"], name: "Caprabo", category: .supermarket),
        Merchant(patterns: ["BONPREU"], name: "Bonpreu", category: .supermarket),
        Merchant(patterns: ["FROIZ"], name: "Froiz", category: .supermarket),
        Merchant(patterns: ["AHORRAMAS"], name: "Ahorramas", category: .supermarket),
        Merchant(patterns: ["COVIRAN"], name: "Coviran", category: .supermarket),
        Merchant(patterns: ["CONDIS"], name: "Condis", category: .supermarket),
        Merchant(patterns: ["LA SIRENA"], name: "La Sirena", category: .supermarket),
        Merchant(patterns: ["SUPERSOL"], name: "Supersol", category: .supermarket),
        Merchant(patterns: ["BLABLACAR"], name: "BlaBlaCar", category: .transport),
        Merchant(patterns: ["OUIGO"], name: "Ouigo", category: .transport),
        Merchant(patterns: ["IRYO"], name: "Iryo", category: .transport),
        Merchant(patterns: ["ALSA"], name: "Alsa", category: .transport),
        Merchant(patterns: ["TMB"], name: "TMB", category: .transport),
        Merchant(patterns: ["FREE NOW", "FREENOW"], name: "Free Now", category: .transport),
        Merchant(patterns: ["EASYPARK"], name: "EasyPark", category: .transport),
        Merchant(patterns: ["PETRONOR"], name: "Petronor", category: .transport),
        Merchant(patterns: ["AVIA"], name: "Avia", category: .transport),
        Merchant(patterns: ["BALLENOIL"], name: "Ballenoil", category: .transport),
        Merchant(patterns: ["PLENERGY"], name: "Plenergy", category: .transport),
        Merchant(patterns: ["TESLA SUPERCHARGER"], name: "Tesla", category: .transport),
        Merchant(patterns: ["DOMINOS", "DOMINO S"], name: "Domino's", category: .eatingOut),
        Merchant(patterns: ["PIZZA HUT"], name: "Pizza Hut", category: .eatingOut),
        Merchant(patterns: ["FOSTERS HOLLYWOOD", "FOSTER S HOLLYWOOD"], name: "Foster's Hollywood", category: .eatingOut),
        Merchant(patterns: ["VIPS"], name: "VIPS", category: .eatingOut),
        Merchant(patterns: ["GINOS"], name: "Ginos", category: .eatingOut),
        Merchant(patterns: ["TGB"], name: "TGB", category: .eatingOut),
        Merchant(patterns: ["FIVE GUYS"], name: "Five Guys", category: .eatingOut),
        Merchant(patterns: ["TACO BELL"], name: "Taco Bell", category: .eatingOut),
        Merchant(patterns: ["SUBWAY"], name: "Subway", category: .eatingOut),
        Merchant(patterns: ["PANS AND COMPANY", "PANS COMPANY"], name: "Pans & Company", category: .eatingOut),
        Merchant(patterns: ["100 MONTADITOS", "MONTADITOS"], name: "100 Montaditos", category: .eatingOut),
        Merchant(patterns: ["DUNKIN"], name: "Dunkin'", category: .eatingOut),
        Merchant(patterns: ["TIM HORTONS"], name: "Tim Hortons", category: .eatingOut),
        Merchant(patterns: ["FOODBOX"], name: "Foodbox", category: .eatingOut),
        Merchant(patterns: ["MOVISTAR PLUS"], name: "Movistar Plus", category: .subscriptions),
        Merchant(patterns: ["DAZN"], name: "DAZN", category: .subscriptions),
        Merchant(patterns: ["FILMIN"], name: "Filmin", category: .subscriptions),
        Merchant(patterns: ["CRUNCHYROLL"], name: "Crunchyroll", category: .subscriptions),
        Merchant(patterns: ["TWITCH"], name: "Twitch", category: .subscriptions),
        Merchant(patterns: ["PATREON"], name: "Patreon", category: .subscriptions),
        Merchant(patterns: ["GITHUB"], name: "GitHub", category: .subscriptions),
        Merchant(patterns: ["GOOGLE ONE", "GOOGLE STORAGE"], name: "Google One", category: .subscriptions),
        Merchant(patterns: ["MICROSOFT", "MSFT"], name: "Microsoft", category: .subscriptions),
        Merchant(patterns: ["NOTION"], name: "Notion", category: .subscriptions),
        Merchant(patterns: ["CANVA"], name: "Canva", category: .subscriptions),
        Merchant(patterns: ["ANTHROPIC", "CLAUDE"], name: "Anthropic", category: .subscriptions),
        Merchant(patterns: ["AUDIBLE"], name: "Audible", category: .subscriptions),
        Merchant(patterns: ["DIGI"], name: "Digi", category: .subscriptions),
        Merchant(patterns: ["YOIGO"], name: "Yoigo", category: .subscriptions),
        Merchant(patterns: ["MASMOVIL"], name: "MásMóvil", category: .subscriptions),
        Merchant(patterns: ["PEPEPHONE"], name: "Pepephone", category: .subscriptions),
        Merchant(patterns: ["O2"], name: "O2", category: .subscriptions),
        Merchant(patterns: ["LOWI"], name: "Lowi", category: .subscriptions),
        Merchant(patterns: ["SIMYO"], name: "Simyo", category: .subscriptions),
        Merchant(patterns: ["JAZZTEL"], name: "Jazztel", category: .subscriptions),
        Merchant(patterns: ["PRIMARK"], name: "Primark", category: .clothing),
        Merchant(patterns: ["SPRINGFIELD"], name: "Springfield", category: .clothing),
        Merchant(patterns: ["SPRINTER"], name: "Sprinter", category: .clothing),
        Merchant(patterns: ["SFERA"], name: "Sfera", category: .clothing),
        Merchant(patterns: ["LEFTIES"], name: "Lefties", category: .clothing),
        Merchant(patterns: ["OYSHO"], name: "Oysho", category: .clothing),
        Merchant(patterns: ["CORTEFIEL"], name: "Cortefiel", category: .clothing),
        Merchant(patterns: ["LEVIS", "LEVI S"], name: "Levi's", category: .clothing),
        Merchant(patterns: ["NIKE"], name: "Nike", category: .clothing),
        Merchant(patterns: ["ADIDAS"], name: "Adidas", category: .clothing),
        Merchant(patterns: ["SHEIN"], name: "Shein", category: .clothing),
        Merchant(patterns: ["VINTED"], name: "Vinted", category: .clothing),
        Merchant(patterns: ["INTIMISSIMI"], name: "Intimissimi", category: .clothing),
        Merchant(patterns: ["LEROY MERLIN"], name: "Leroy Merlin", category: .shopping),
        Merchant(patterns: ["BRICOMART"], name: "Bricomart", category: .shopping),
        Merchant(patterns: ["BAUHAUS"], name: "Bauhaus", category: .shopping),
        Merchant(patterns: ["CONFORAMA"], name: "Conforama", category: .shopping),
        Merchant(patterns: ["WORTEN"], name: "Worten", category: .shopping),
        Merchant(patterns: ["FNAC"], name: "Fnac", category: .shopping),
        Merchant(patterns: ["APPLE STORE"], name: "Apple Store", category: .shopping),
        Merchant(patterns: ["WALLAPOP"], name: "Wallapop", category: .shopping),
        Merchant(patterns: ["EBAY"], name: "eBay", category: .shopping),
        Merchant(patterns: ["TEMU"], name: "Temu", category: .shopping),
        Merchant(patterns: ["CASA DEL LIBRO"], name: "Casa del Libro", category: .shopping),
        Merchant(patterns: ["EASYJET"], name: "easyJet", category: .travel),
        Merchant(patterns: ["TRANSAVIA"], name: "Transavia", category: .travel),
        Merchant(patterns: ["LUFTHANSA"], name: "Lufthansa", category: .travel),
        Merchant(patterns: ["AIR EUROPA"], name: "Air Europa", category: .travel),
        Merchant(patterns: ["KLM"], name: "KLM", category: .travel),
        Merchant(patterns: ["BRITISH AIRWAYS"], name: "British Airways", category: .travel),
        Merchant(patterns: ["EDREAMS"], name: "eDreams", category: .travel),
        Merchant(patterns: ["KAYAK"], name: "Kayak", category: .travel),
        Merchant(patterns: ["HOSTELWORLD"], name: "Hostelworld", category: .travel),
        Merchant(patterns: ["HERTZ"], name: "Hertz", category: .travel),
        Merchant(patterns: ["AVIS"], name: "Avis", category: .travel),
        Merchant(patterns: ["SIXT"], name: "Sixt", category: .travel),
        Merchant(patterns: ["EUROPCAR"], name: "Europcar", category: .travel),
        Merchant(patterns: ["NINTENDO"], name: "Nintendo", category: .leisure),
        Merchant(patterns: ["XBOX"], name: "Xbox", category: .leisure),
        Merchant(patterns: ["EPIC GAMES"], name: "Epic Games", category: .leisure),
        Merchant(patterns: ["TICKETEA"], name: "Ticketea", category: .leisure),
        Merchant(patterns: ["EVENTBRITE"], name: "Eventbrite", category: .leisure),
        Merchant(patterns: ["FEVER"], name: "Fever", category: .leisure),
        Merchant(patterns: ["KINEPOLIS"], name: "Kinépolis", category: .leisure),
        Merchant(patterns: ["LOTERIAS", "LOTERIA"], name: "Loterías", category: .leisure),
        Merchant(patterns: ["BET365"], name: "bet365", category: .leisure),
        Merchant(patterns: ["CODERE"], name: "Codere", category: .leisure),
        Merchant(patterns: ["BASIC FIT", "BASICFIT"], name: "Basic-Fit", category: .leisure),
        Merchant(patterns: ["MCFIT"], name: "McFit", category: .leisure),
        Merchant(patterns: ["VIVAGYM"], name: "VivaGym", category: .leisure),
        Merchant(patterns: ["ALTAFIT"], name: "Altafit", category: .leisure),
        Merchant(patterns: ["HOLMES PLACE"], name: "Holmes Place", category: .leisure),
        Merchant(patterns: ["HOLALUZ"], name: "Holaluz", category: .housing),
        Merchant(patterns: ["OCTOPUS ENERGY"], name: "Octopus Energy", category: .housing),
        Merchant(patterns: ["CANAL ISABEL II"], name: "Canal de Isabel II", category: .housing),
        Merchant(patterns: ["EMASESA"], name: "Emasesa", category: .housing),
        Merchant(patterns: ["AQUALIA"], name: "Aqualia", category: .housing),
        Merchant(patterns: ["AGUAS DE"], name: "Aguas", category: .housing),
        Merchant(patterns: ["SANITAS"], name: "Sanitas", category: .insurance),
        Merchant(patterns: ["ASISA"], name: "Asisa", category: .insurance),
        Merchant(patterns: ["DKV"], name: "DKV", category: .insurance),
        Merchant(patterns: ["LINEA DIRECTA"], name: "Línea Directa", category: .insurance),
        Merchant(patterns: ["GENERALI"], name: "Generali", category: .insurance),
        Merchant(patterns: ["ALLIANZ"], name: "Allianz", category: .insurance),
        Merchant(patterns: ["OCASO"], name: "Ocaso", category: .insurance),
        Merchant(patterns: ["PELAYO"], name: "Pelayo", category: .insurance),
        Merchant(patterns: ["MUTUA MADRILENA"], name: "Mutua Madrileña", category: .insurance),
        Merchant(patterns: ["DGT"], name: "DGT", category: .taxes),
        Merchant(patterns: ["TESORERIA GENERAL", "SEGURIDAD SOCIAL"], name: "Tesorería S.S.", category: .taxes),
        Merchant(patterns: ["AYUNTAMIENTO"], name: "Ayuntamiento", category: .taxes),
        Merchant(patterns: ["QUIRONSALUD"], name: "Quirónsalud", category: .health),
        Merchant(patterns: ["VITALDENT"], name: "Vitaldent", category: .health),
        Merchant(patterns: ["CLINICA BAVIERA"], name: "Clínica Baviera", category: .health),
        Merchant(patterns: ["COURSERA"], name: "Coursera", category: .education),
        Merchant(patterns: ["DUOLINGO"], name: "Duolingo", category: .education),
        Merchant(patterns: ["BABBEL"], name: "Babbel", category: .education),
        Merchant(patterns: ["PLATZI"], name: "Platzi", category: .education),
        Merchant(patterns: ["EDX"], name: "edX", category: .education),
        Merchant(patterns: ["CETELEM"], name: "Cetelem", category: .loans),
        Merchant(patterns: ["COFIDIS"], name: "Cofidis", category: .loans)
    ]

    struct Keyword {
        let words: [String]
        let category: FinanceCategory
        let confidence: Double
    }

    /// Generic fallbacks, weaker than a known merchant.
    static let keywords: [Keyword] = [
        Keyword(words: ["FARMACIA", "PHARMACY", "PARAFARMACIA", "CLINICA", "HOSPITAL", "DENTISTA", "OPTICA"], category: .health, confidence: 0.8),
        Keyword(words: ["RESTAURANTE", "RESTAURANT", "BAR", "CAFETERIA", "CAFE", "PIZZERIA", "TAPAS", "CERVECERIA", "BURGER"], category: .eatingOut, confidence: 0.75),
        Keyword(words: ["SUPERMERCADO", "SUPERMARKET", "HIPERMERCADO", "FRUTERIA", "CARNICERIA", "PANADERIA"], category: .supermarket, confidence: 0.75),
        Keyword(words: ["GASOLINERA", "COMBUSTIBLE", "PEAJE", "PARKING", "APARCAMIENTO", "TAXI", "METRO", "AUTOBUS", "TRANVIA"], category: .transport, confidence: 0.75),
        Keyword(words: ["HOTEL", "HOSTAL", "VUELO", "AEROPUERTO"], category: .travel, confidence: 0.7),
        Keyword(words: ["ALQUILER", "COMUNIDAD", "HIPOTECA", "RENT"], category: .housing, confidence: 0.75),
        Keyword(words: ["SEGURO", "INSURANCE"], category: .insurance, confidence: 0.75),
        Keyword(words: ["IMPUESTO", "HACIENDA", "TASA", "IBI"], category: .taxes, confidence: 0.75),
        Keyword(words: ["UNIVERSIDAD", "MATRICULA", "ACADEMIA", "COLEGIO"], category: .education, confidence: 0.7),
        Keyword(words: ["CINE", "TEATRO", "CONCIERTO", "GIMNASIO", "GYM"], category: .leisure, confidence: 0.7),
        Keyword(words: ["SUSCRIPCION", "SUBSCRIPTION"], category: .subscriptions, confidence: 0.7),
        Keyword(words: ["PRESTAMO", "LOAN", "FINANCIACION", "CUOTA PRESTAMO"], category: .loans, confidence: 0.8),
        Keyword(words: ["ELECTRICIDAD", "ELECTRICITY", "SUMINISTRO", "ADMINISTRACION FINCAS", "COMUNIDAD PROPIETARIOS"], category: .housing, confidence: 0.75),
        Keyword(words: ["MEDICO", "DOCTOR", "FISIOTERAPIA", "FISIO", "PSICOLOGO", "PSICOLOGIA", "FARMA", "ODONTOLOGIA", "DENTAL"], category: .health, confidence: 0.75),
        Keyword(words: ["PELUQUERIA", "BARBERIA", "ESTETICA", "MASAJE", "SPA"], category: .leisure, confidence: 0.65),
        Keyword(words: ["LIBRERIA", "FERRETERIA", "BAZAR", "TIENDA", "PAPELERIA", "JUGUETERIA"], category: .shopping, confidence: 0.65),
        Keyword(words: ["MULTA", "SANCION", "TRIBUTO", "AYUNTAMIENTO"], category: .taxes, confidence: 0.7),
        Keyword(words: ["CURSO", "ESCUELA", "IDIOMAS", "MASTER"], category: .education, confidence: 0.65),
        Keyword(words: ["AHORRO", "HUCHA", "SAVINGS"], category: .savings, confidence: 0.65),
        Keyword(words: ["TAPERIA", "ASADOR", "MESON", "HAMBURGUESERIA", "HELADERIA", "PASTELERIA", "TABERNA", "BODEGA", "KEBAB", "SUSHI", "PIZZA"], category: .eatingOut, confidence: 0.75)
    ]

    static let incomeKeywords: [Keyword] = [
        Keyword(words: ["NOMINA", "PAYROLL", "SALARIO", "SALARY", "SUELDO"], category: .salary, confidence: 0.92),
        Keyword(words: ["PENSION", "SEPE", "PRESTACION DESEMPLEO", "HONORARIOS", "FREELANCE"], category: .salary, confidence: 0.78),
        Keyword(words: ["INTERESES", "DIVIDENDO", "DIVIDEND"], category: .savings, confidence: 0.75)
    ]

    /// Generic movements that cannot be classified without the user.
    static let transferKeywords = ["TRANSFERENCIA", "TRANSFER", "BIZUM", "TRASPASO", "INGRESO EN CUENTA"]

    // MARK: Matching

    /// Immutable catalog patterns are prepared once, rather than folded and tokenized for
    /// every comparison in imports and recurring-payment analytics. No financial data is cached.
    private static let preparedPatterns: [String: String] = {
        let patterns = merchants.flatMap(\.patterns) + keywords.flatMap(\.words)
            + incomeKeywords.flatMap(\.words) + transferKeywords
            + ["OPENAI", "CHATGPT", "ANTHROPIC", "CLAUDE", "CREDIT", "API", "TOP UP", "TOPUP"]
        return Dictionary(uniqueKeysWithValues: Set(patterns).map { ($0, searchPattern($0)) })
    }()

    /// The same patterns as UTF-8 bytes: searching bytes is far cheaper than `String.contains`,
    /// and every imported or analysed movement runs through hundreds of these.
    private static let preparedBytes: [String: [UInt8]] = preparedPatterns.mapValues { Array($0.utf8) }

    private static let preparedMerchants: [(merchant: Merchant, patterns: [[UInt8]])] =
        merchants.map { merchant in
            (merchant, merchant.patterns.map { Array((preparedPatterns[$0] ?? searchPattern($0)).utf8) }.filter { !$0.isEmpty })
        }

    private static func contains(_ haystack: UnsafeBufferPointer<UInt8>, _ needle: [UInt8]) -> Bool {
        let n = needle.count
        guard n > 0, haystack.count >= n, let base = haystack.baseAddress else { return false }
        let first = needle[0]
        let last = haystack.count - n
        var i = 0
        while i <= last {
            if base[i] == first && (n == 1 || memcmp(base + i, needle, n) == 0) { return true }
            i += 1
        }
        return false
    }

    private static func searchPattern(_ pattern: String) -> String {
        let p = tokenized(pattern)
        guard !p.isEmpty else { return "" }
        return " " + p + (p.count <= 4 ? " " : "")
    }

    /// Letters/digits only, uppercased, accent-free, single spaces: "APPLE.COM/BILL" → "APPLE COM BILL".
    static func tokenized(_ text: String) -> String {
        let folded = TransactionFingerprint.normalize(text)
        var out = ""
        var lastWasSpace = true
        for ch in folded {
            if ch.isLetter || ch.isNumber { out.append(ch); lastWasSpace = false }
            else if !lastWasSpace { out.append(" "); lastWasSpace = true }
        }
        return out.trimmingCharacters(in: .whitespaces)
    }

    /// Left word boundary always; right boundary only for short patterns so MCDONALD matches MCDONALDS.
    static func matches(_ tokenizedText: String, pattern: String) -> Bool {
        let needle = preparedBytes[pattern] ?? Array(searchPattern(pattern).utf8)
        guard !needle.isEmpty else { return false }
        var padded = " " + tokenizedText + " "
        return padded.withUTF8 { contains($0, needle) }
    }

    static func merchant(in tokenizedText: String) -> Merchant? {
        var padded = " " + tokenizedText + " "
        return padded.withUTF8 { haystack in
            preparedMerchants.first { entry in entry.patterns.contains { contains(haystack, $0) } }?.merchant
        }
    }
}
