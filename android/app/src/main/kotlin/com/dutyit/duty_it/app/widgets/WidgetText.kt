package com.dutyit.app.widgets

/** What kind of employer a posting is from: the Dart `FacilityType`. */
internal enum class Facility(val code: String, val label: String) {
    HOSPITAL("HOSPITAL", "병원·의원"),
    CARE_HOSPITAL("CARE_HOSPITAL", "요양병원"),
    CARE_FACILITY("CARE_FACILITY", "요양원·복지시설"),
    OTHER("OTHER", "그 외");

    companion object {
        /** No hospitals, though their postings may have the word. */
        private val notHospital = Regex("이송단|구급차|응급환자이송|동물 ?병원")
        private val elderlyHospital = Regex("요양 ?병원|노인병원|노인전문병원")
        private val hospitals = Regex("병원|의원|의료원|의학원|암센터|혈액원|보건소")

        /** Neither, though the industry they give may be health or care. */
        private val neither = Regex("교육원|간호학원|산후조리원")
        private val medicalIndustry = Regex("병원|의원|의료업|보건업")
        private val careFacilities =
            Regex("요양원|요양센터|복지|재가|주간보호|주야간|데이케어|방문|실버|양로|케어|노인")
        private val careIndustry = Regex("노인|복지|요양")

        fun of(company: String, title: String, industry: String): Facility {
            val text = "$company $title"
            if (notHospital in text) return OTHER
            if (elderlyHospital in text || "요양 병원" in industry) return CARE_HOSPITAL
            if (hospitals in text) return HOSPITAL
            if (neither in text) return OTHER
            val looksLikeCare = careFacilities in text
            if (medicalIndustry in industry && !looksLikeCare) return HOSPITAL
            return if (looksLikeCare || careIndustry in industry) CARE_FACILITY else OTHER
        }

        fun parse(codes: String?): Set<Facility> =
            codes.orEmpty().split(",").mapNotNull { code -> entries.find { it.code == code } }.toSet()

        fun join(facilities: Set<Facility>): String =
            entries.filter { it in facilities }.joinToString(",") { it.code }
    }
}

/**
 * Short wording for the widgets: the Dart `WidgetText`. `test/fixtures/home_widgets.json` holds
 * both to the same answers.
 */
internal object WidgetText {
    // The spaces `\s` means differ between Android and the desktop that runs the tests.
    private const val SPACE = """\s 　"""

    private val spaces = Regex("[$SPACE]+")
    private val leadingMark = Regex("^[$SPACE★☆♥♡●○■□◆◇▶▷※*~!·•]+")
    private val leadingBracket = Regex("""^(?:\[([^\[\]]*)\]|【([^【】]*)】)[$SPACE]*(.*)$""")
    private val leadingSeparator = Regex("""^[$SPACE\-–—:·|,_]+""")

    /** Labels that say only that this is a notice. */
    private val label = Regex(
        "^(?:[0-9]{4}년?|신규|상시|긴급|급구|추가|재|직원|채용|모집|공고|대행|구인|안내|공지|알림)*$",
    )
    private const val SHORTEST_TITLE = 6

    fun cleanTitle(title: String, owner: String): String {
        val line = line(title)
        val name = bare(owner)
        var clean = line.replaceFirst(leadingMark, "")
        val kept = mutableListOf<String>()
        while (true) {
            val match = leadingBracket.find(clean)?.groupValues ?: break
            val text = line(match[1].ifEmpty { match[2] })
            val bareText = bare(text)
            val namesOwner = bareText.isNotEmpty() && bareText in name
            if (!namesOwner && label !in bareText) kept += text
            clean = match[3].replaceFirst(leadingMark, "")
        }
        return (kept + clean).filter(String::isNotEmpty).joinToString(" ").ifEmpty { line }
    }

    fun eventTitle(title: String, host: String): String {
        val clean = cleanTitle(title, host)
        val name = line(host)
        if (name.isEmpty() || !clean.startsWith(name)) return clean
        val rest = clean.removePrefix(name).replaceFirst(leadingSeparator, "")
        return if (rest.length < SHORTEST_TITLE) clean else rest
    }

    private val legalForm = Regex(
        """^(?:\((?:주|유|재|사|의|학|사복)\)|㈜|주식회사|유한회사|유한책임회사|합자회사|합명회사|""" +
            """재단법인|사단법인|의료법인|학교법인|사회복지법인|협동조합)[$SPACE]*""",
    )
    private val trailingLegalForm = Regex("""[$SPACE]*(?:\((?:주|유|재|사|의|학)\)|㈜)$""")
    private val namedInBrackets = Regex("""\(([^()]*(?:병[$SPACE]?원|의원|요양원))\)$""")
    private val foundation = Regex("""^.*?재단[$SPACE]*(?=.*(?:병원|의원|요양원))""")

    fun organization(name: String): String {
        val line = line(name).replace('（', '(').replace('）', ')')
        var plain = line
        while (true) {
            val next = plain.replaceFirst(legalForm, "")
            if (next == plain) break
            plain = next
        }
        plain = plain.ifEmpty { line }.replaceFirst(trailingLegalForm, "")
        namedInBrackets.find(plain)?.let { return line(it.groupValues[1]) }
        return plain.replaceFirst(foundation, "")
    }

    fun line(text: String): String = text.replace(spaces, " ").trim()

    private fun bare(text: String): String = text.replace(spaces, "")

    private val postalCode = Regex("""^(?:\([0-9]{5}\)|[0-9]{5})[$SPACE]*""")
    private val regionSuffix = Regex("(?:특별시|광역시|자치시|자치도|[시도])$")
    private val district = Regex("^[가-힣]+[시군구]$")
    private val shortRegions = mapOf(
        "서울특별시" to "서울", "부산광역시" to "부산", "대구광역시" to "대구", "인천광역시" to "인천",
        "광주광역시" to "광주", "대전광역시" to "대전", "울산광역시" to "울산", "세종특별자치시" to "세종",
        "경기도" to "경기", "강원도" to "강원", "강원특별자치도" to "강원", "충청북도" to "충북",
        "충청남도" to "충남", "전라북도" to "전북", "전북특별자치도" to "전북", "전라남도" to "전남",
        "전남광주통합특별시" to "전남광주",
        "경상북도" to "경북", "경상남도" to "경남", "제주특별자치도" to "제주",
    )

    /** "경남 김해시", or "서울 외 3곳" for a posting open in many regions. */
    fun place(location: String): String {
        val address = line(location).replaceFirst(postalCode, "")
        val places = address.split(",").map(String::trim)
        // An address can hold commas too, but its parts are longer.
        if (places.size > 1 && places.all { it.length in 1..8 && ' ' !in it }) {
            return "${shortRegions[places[0]] ?: places[0]} 외 ${places.size - 1}곳"
        }
        val parts = address.split(" ").filter(String::isNotEmpty)
        val region = parts.firstOrNull() ?: return ""
        val short = shortRegions[region]
            ?: region.takeIf { it in shortRegions.values || regionSuffix in it }
            ?: return address
        if (parts.size > 1 && district in parts[1]) return "$short ${parts[1]}"
        return if (short == "세종") short else address
    }

    private val entity = Regex("&(#(?:[xX][0-9a-fA-F]+|[0-9]+)|[a-zA-Z][a-zA-Z0-9]+);")
    private val entityNames = mapOf(
        "amp" to "&", "apos" to "'", "gt" to ">", "lt" to "<", "nbsp" to " ", "quot" to "\"",
    )

    /** Posting titles carry HTML entities, which the app decodes. */
    fun decodeEntities(text: String): String = entity.replace(text) { match ->
        val name = match.groupValues[1]
        val decoded = when {
            !name.startsWith("#") -> entityNames[name.lowercase()]
            else -> {
                val isHex = name.length > 2 && name[1] in "xX"
                val code = name.drop(if (isHex) 2 else 1).toIntOrNull(if (isHex) 16 else 10)
                code?.takeIf { Character.isValidCodePoint(it) && it !in 0xD800..0xDFFF }
                    ?.let { String(Character.toChars(it)) }
            }
        }
        decoded ?: match.value
    }.trim()
}

/** The regions a widget can follow: the Dart `WidgetRegions`. */
internal object Regions {
    /** Short names by code, in the order of the app's filter. */
    val names = linkedMapOf(
        "SEOUL" to "서울", "GYEONGGI" to "경기", "INCHEON" to "인천", "DAEJEON" to "대전",
        "SEJONG" to "세종", "CHUNGNAM" to "충남", "CHUNGBUK" to "충북", "GWANGJU" to "광주",
        "JEONNAM" to "전남", "JEONBUK" to "전북", "DAEGU" to "대구", "GYEONGBUK" to "경북",
        "BUSAN" to "부산", "ULSAN" to "울산", "GYEONGNAM" to "경남", "GANGWON" to "강원",
        "JEJU" to "제주",
    )

    /** Areas people commute within. */
    private val groups = listOf(
        "전국" to "", "수도권" to "SEOUL,GYEONGGI,INCHEON", "부울경" to "BUSAN,ULSAN,GYEONGNAM",
        "대구·경북" to "DAEGU,GYEONGBUK", "광주·전남" to "GWANGJU,JEONNAM",
        "충청권" to "DAEJEON,SEJONG,CHUNGBUK,CHUNGNAM",
    ).map { (name, codes) -> name to parse(codes) }

    /** Comma-separated codes, without any that is not a region. */
    fun parse(codes: String?): Set<String> =
        codes.orEmpty().split(",").filterTo(mutableSetOf(), names::containsKey)

    fun inOrder(regions: Set<String>): List<String> = names.keys.filter(regions::contains)

    fun join(regions: Set<String>): String = inOrder(regions).joinToString(",")

    fun label(regions: Set<String>): String {
        groups.find { it.second == regions }?.let { return it.first }
        val found = inOrder(regions).mapNotNull(names::get)
        return when (found.size) {
            0 -> "전국"
            1 -> found[0]
            else -> "${found[0]} 외 ${found.size - 1}곳"
        }
    }

    /** What the widget's settings offer, wider areas first. */
    val choices: List<Set<String>> = listOf(
        "", "SEOUL,GYEONGGI,INCHEON", "SEOUL", "GYEONGGI", "INCHEON", "BUSAN,ULSAN,GYEONGNAM",
        "BUSAN", "ULSAN", "GYEONGNAM", "DAEGU,GYEONGBUK", "DAEGU", "GYEONGBUK", "GWANGJU,JEONNAM",
        "GWANGJU", "JEONNAM", "JEONBUK", "DAEJEON,SEJONG,CHUNGBUK,CHUNGNAM", "DAEJEON", "SEJONG",
        "CHUNGBUK", "CHUNGNAM", "GANGWON", "JEJU",
    ).map(::parse)
}
