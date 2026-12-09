import Testing

@testable import SlovoCore

// Contract: `DoubleMetaphone.codes(of:)` is the Double Metaphone of `DoubleMetaphone.java` from
// Apache Commons Codec, release 1.23.0 (tag `rel/commons-codec-1.23.0`, commit
// 1147e788058ee67509616903cbe2ddd149e02a04, Apache License 2.0), with three changes: no
// four-character cap, a set of non-empty codes, and a character with no rule repeating the
// previous step. Exactness is the requirement: a code is a byte-exact key.
// The words of `commonsCodecCases` come from `DoubleMetaphoneTest.java` and
// `DoubleMetaphone2Test.java` of that release (surnames from Stephen Woodbridge's PHP test
// program), cut to a sample. The expected codes of a row equal the output of the Python `Metaphone`
// 0.6 package, except where a comment names the Commons Codec condition whose rule the code keeps.
// Table format: `key code code ...`; `_` in a code stands for a space.
@Suite("Double Metaphone")
struct DoubleMetaphoneTests {
    private func expect(_ key: String, _ codes: String..., sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(DoubleMetaphone.codes(of: key) == Set(codes), Comment(rawValue: key), sourceLocation: sourceLocation)
    }

    private func expectRows(_ table: String, sourceLocation: SourceLocation = #_sourceLocation) {
        for row in table.split(separator: "\n") {
            let fields = row.split(separator: " ").map(String.init)
            let expected = Set(fields.dropFirst().map { $0.replacingOccurrences(of: "_", with: " ") })
            #expect(DoubleMetaphone.codes(of: fields[0]) == expected, Comment(rawValue: String(row)), sourceLocation: sourceLocation)
        }
    }

    /// Stated sensitivity: a doubled letter that no longer skips its twin → `abba` gives `APP` → RED.
    @Test
    func vowelsAndDoubledLetters() {
        expectRows("""
        a A
        bo P
        abba AP
        fluff FLF
        kick KK
        nine NN
        quick KK
        vivid FFT
        summer SMR
        apple APL
        cupboard KPRT
        carry KR
        bottle PTL
        catfood KTFT
        adder ATR
        mass MS
        """)
    }

    /// Stated sensitivity: dropping `&& !contains(index + 1, "CE", "CI")` from the last K rule of
    /// `stepC` → `mccellan` skips its `CE` and gives `MKLN` → RED.
    @Test
    func cRules() {
        expectRows("""
        bacher PKR
        macher MKR
        bach PK
        chianti KNT
        caesar SSR
        michael MKL MXL
        chemistry KMSTR
        chorus KRS
        character KRKTR
        charis KRS
        chymist KMST
        chore XR
        schmidt SMT XMT
        orchestra ARKSTR
        architect ARKTKT
        orchid ARKT
        achtung AKTNK
        ochre AKR
        chair XR
        mcheyne MKN
        rachel RKL RXL
        czerny SRN XRN
        wicz AKS FKTS
        focaccia FKX
        accident AKSTNT
        success SKSS
        bacci PX
        bacchus PKS
        mcclelland MKLLNT
        mccain MKN
        mccellan MKSLN
        back PK
        acquire AKR
        city ST
        special SPSL SPXL
        society SST SXT
        precio PRS PRX
        cat KT
        """)
    }

    /// Stated sensitivity: dropping the `index - 3` distance from Parker's rule in `stepGH` →
    /// `bough` gives `PK` → RED.
    @Test
    func gRules() {
        expectRows("""
        gney N
        agnes AKNS ANS
        signal SKNL SNL
        wagner AKNR FKNR
        tagliatelle TKLTL TLTL
        gym JM KM
        gel JL KL
        eager AJR AKR
        danger TNJR TNKR
        ranger RNJR RNKR
        manger MNJR MNKR
        tiger TJR TKR
        biology PLJ PLK
        energy ANRJ ANRK
        gentle JNTL KNTL
        magic MJK MKK
        get KT
        biaggi PJ PK
        dog TK
        egg AK
        ghost KST
        ghislaine JLN
        burgh PRK
        bright PRT
        bough P
        though 0 T
        brougham PRM
        laugh LF
        cough KF
        alleghany ALKN
        night NT
        sigh S
        edge AJ
        edgar ATKR
        """)
    }

    /// Stated sensitivity: dropping the `ME`/`MA` exclusion of the silent final R in `stepR` →
    /// `maier` gains a second code `MRR` → RED.
    @Test
    func hjlprRules() {
        expectRows("""
        hello HL
        ahead AHT
        ah A
        josephine HSFN JSFN
        john AN JN
        major MHR MJR
        raj R_ RJ
        injury ANJR
        bajt PT
        sjar SR
        hajj HJ
        cabrillo KPR KPRL
        gallegos KKS KLKS
        villa F FL
        allegra AKR ALKR
        phone FN
        cavalier KFL KFLR
        premier PRM PRMR
        maier MR
        """)
    }

    /// Stated sensitivity: dropping the `isSlavoGermanic` choice of the `SIO`/`SIA` rule in `stepS`
    /// → `kasia` gains the code `KX` → RED.
    @Test
    func sRules() {
        expectRows("""
        island ALNT
        carlisle KRLL
        sugar SKR XKR
        shop XP
        shoek SK
        mansion MNSN MNXN
        kasia KS
        smith SM0 XMT
        szymanski SMNSK XMNSK
        kowalsz KLS KLX
        scene SN
        school SKL
        schermer SKRMR XRMR
        schlager SLJR XLKR
        schwarz XFRTS XRS
        schem SKM
        scream SKM
        artois ART ARTS
        resnais RSN RSNS
        """)
    }

    /// Stated sensitivity: dropping the `OM`/`AM` exception of `TH` in `stepT` → `thomas` gains the
    /// code `0MS` → RED.
    @Test
    func twxzRules() {
        expectRows("""
        nation NXN
        martian MRXN
        match MX
        thin 0N TN
        thomas TMS
        wright RT
        awry AR
        wasserman ASRMN FSRMN
        whale AL
        arnow ARN ARNF
        kowalewski KLFSK KLSK
        schwab XFP XP
        filipowicz FLPFX FLPTS
        awe A
        xavier SF SFR
        tax TKS
        breaux PR
        roux R
        bordiaux PRT
        excel AKSL
        axx AKS
        zhao J
        mozart MSRT
        kaz KS KTS
        waltz ALTS FLTS
        pizza PS PTS
        blitz PLTS
        """)
    }

    /// Stated sensitivity: the Q entry of the `doubling` table giving S instead of K → `quick` gives
    /// `SK` → RED. The last two rows are the `Ç` and `Ñ` rules.
    @Test
    func commonsCodecCases() {
        expectRows("""
        testing TSTNK
        The 0 T
        quick KK
        brown PRN
        fox FKS
        jumped AMPT JMPT
        over AFR
        the 0 T
        lazy LS
        dogs TKS
        MacCafferey MKFR
        Stephan STFN
        Kuczewski KSSK KXFSK
        McClelland MKLLNT
        xenophobia SNFP
        Kutchefski KXFSK
        Fokker FKR
        Joqqi AK JK
        Hovvi HF
        Czerny SRN XRN
        ANGHELINA ANKLN
        Alcock ALKK
        Astwood ASTT
        Benningham PNNKM
        Bradstreet PRTSTRT
        Clark KLRK
        Collier KL KLR
        Dorfman TRFMN
        Eberhard APRRT
        Farnsworth FRNSR0 FRNSRT
        Gage KJ KK
        Gybbes JPS KPS
        How H HF
        Huybertsen HPRTSN
        Long LNK
        Pierce PRS
        Stephenson STFNSN
        Thwaits 0TS TTS
        Webb AP FP
        Willets ALTS FLTS
        Worthen AR0N FRTN
        """)
        expectRows("""
        ça S
        mañana MNN
        """)
    }

    /// Stated sensitivity: capping each code at four characters, as Commons Codec does → every row
    /// here loses its tail → RED.
    @Test
    func codesKeepTheirFullLength() {
        expectRows("""
        encyclopedia ANSKLPT
        tchaikovsky XKFSK
        schwarzenegger XFRTSNKR XRSNKR
        constantinople KNSTNTNPL
        """)
    }

    /// Stated sensitivity: dropping the filter of empty codes → `h264` gives the set `[""]` → RED.
    @Test
    func equalCodesAreOneAndEmptyCodesAreLeftOut() {
        #expect(DoubleMetaphone.codes(of: "bo") == ["P"])
        #expect(DoubleMetaphone.codes(of: "smith") == ["SM0", "XMT"])
        #expect(DoubleMetaphone.codes(of: "").isEmpty)
        #expect(DoubleMetaphone.codes(of: "h264").isEmpty)
        #expect(DoubleMetaphone.codes(of: "ʹ").isEmpty)
        #expect(DoubleMetaphone.codes(of: "#a").isEmpty)
    }

    /// A character with no rule appends again what the previous step appended and moves on as far as
    /// it did. Commons Codec skips such a character: it gives `TPKN` for `D'Aubigny`.
    /// Stated sensitivity: skipping the character instead of repeating the step → `denʹ` gives `TN`;
    /// repeating the text but moving on by one character → `shʹb` gives `XXP` → RED.
    @Test
    func unruledCharactersRepeatThePreviousStep() {
        expectRows("""
        denʹ TNN
        obʺem APPM
        aʿin AAN
        c# KK
        axʹ AKSKS
        shʹa XX
        shʹb XX
        thʹa 00 TT
        thʹb 00 TT
        phʹa FF
        ckʹa KK
        bbʹa PP
        bbʹb PP
        ddʹa TT
        tionʹa XNN
        wiczʹa AKSS FKTSTS
        cc1a KK
        abeʹ AP
        abhʹ AP
        aʹb AAP
        ab1 APP
        ab1c APPK
        baʹd PT
        ab## APPP
        b123c PPPPK
        d'aubigny TTPKN TTPN
        """)
    }

    /// Before the first step nothing is appended and the scan moves on by one character.
    /// Stated sensitivity: a start-up step that appends `A` → `2fa` gives `AF` → RED.
    @Test
    func unruledCharactersBeforeTheFirstStepAppendNothing() {
        expectRows("""
        ʹden TN
        2fa F
        ʺsad ST
        ʿdon TN
        7ab P
        ʺx KS
        """)
    }

    /// A leading X and a space are not remembered for the repeat: `xʹ` gives `S`, as the Python
    /// package does. A space is skipped, and nothing is trimmed (Commons Codec trims).
    /// Stated sensitivity: remembering the leading X → `xʹ` gives `SS`; remembering a space →
    /// `ab #` gives `APPP` → RED.
    @Test
    func aLeadingXAndASpaceAreNotRepeated() {
        expectRows("""
        xʹ S
        x#t ST
        x1sk SSK
        axʹt AKSKST
        """)
        expect("ab #", "APP")
        expect("ab c#", "APKK")
        expect(" ab", "P")
        expect("a  b", "AP")
    }

    /// Stated sensitivity: dropping the upper-casing of the key → no lower-case letter has a rule →
    /// `smith` gives no code → RED.
    @Test
    func caseAndAccentsAreRead() {
        #expect(DoubleMetaphone.codes(of: "smith") == ["SM0", "XMT"])
        expect("SMITH", "SM0", "XMT")
        expect("SCHMIDT", "SMT", "XMT")
        expect("ÇA", "S")
        expect("MAÑANA", "MNN")
        expect("ña", "N")
    }

    /// The rules that read a space: `SAN ` and the `Mac C...` family.
    /// Stated sensitivity: dropping the ` C`, ` Q`, ` G` rule of `stepC` → the second C gives its own K
    /// and `mac caffrey` gives `MKKFR` → RED.
    @Test
    func rulesThatReadASpace() {
        expect("san jose", "SNHS")
        expect("mac caffrey", "MKFR")
    }

    /// Rows where the Python package gives other codes. Each keeps the Commons Codec rule named
    /// above it; the package's codes are in the comment.
    /// Stated sensitivity: changing the rule named above a row → that row changes → RED (for
    /// `conditionM0`: dropping its `UMB` clause makes `thumb` give `0MP`, `TMP`).
    @Test
    func whereCommonsCodecDiffersFromThePythonPackage() {
        // conditionM0: the M of "-umb" and "-umber" swallows the B. Package: `0MP`, `TMP`; `NMPR`.
        expect("thumb", "0M", "TM")
        expect("number", "NMR")
        // conditionCH1, last clause: a CH at the end of the word after A, O, U or E is K.
        // Package: `AK`, `AX`; `X`.
        expect("each", "AK")
        expect("ch", "K")
        // handleGH, last branch: GH after a vowel is K. Package: nothing before the fourth letter
        // (`AA`; `T`).
        expect("agha", "AK")
        expect("tagh", "TK")
        // handleGH appends nothing for Parker's rule and for GH after I. Package: appends the previous
        // step again (`HH`, `HH`), and a later unruled character moves on by one (`FT`).
        expect("hugh", "H")
        expect("high", "H")
        expect("figh1t", "F")
        // handleG: the soft G of "-ier" is J only. Package: `PJ`, `PKR`.
        expect("bogier", "PJ", "PJR")
        // handleJ: "jose" as the whole four-letter word is H only. Package: `HS`, `JS`.
        expect("jose", "HS")
    }
}
