import SwiftUI
import AVFAudio

/// The server has already calculated every landing, line and card. Only draw
/// a playback path if its supplied counts agree with the recorded landings.
enum PlatePresentation {
    static let palaces = ["大安","留连","速喜","赤口","小吉","空亡"]
    struct Step: Equatable { let stage: Int; let palace: String; let count: Int }

    static func walk(landings: [String], counts: [Int]) -> [Step] {
        var result = [Step]()
        var start = 0
        for (index, landing) in landings.enumerated() {
            guard counts.indices.contains(index), (1...30).contains(counts[index]),
                  palaces[(start + counts[index] - 1) % 6] == landing else {
                return landings.enumerated().map { Step(stage: $0.offset, palace: $0.element, count: 0) }
            }
            for step in 0..<counts[index] {
                result.append(Step(stage: index, palace: palaces[(start + step) % 6], count: step + 1))
            }
            start = (start + counts[index] - 1) % 6
        }
        return result
    }

    static func lines(_ detail: String?) -> [Bool] {
        let trigrams: [Character:String] = ["乾":"111", "兑":"011", "离":"101", "震":"001",
                                             "巽":"110", "坎":"010", "艮":"100", "坤":"000"]
        let parts = (detail ?? "").filter { !$0.isWhitespace }.components(separatedBy: "·")
        guard parts.count == 2, parts[0].hasPrefix("上卦"), parts[1].hasPrefix("下卦"),
              let a = parts[0].last, let b = parts[1].last,
              let upper = trigrams[a], let lower = trigrams[b] else { return [] }
        return (upper + lower).map { $0 == "1" }
    }

    static func movingLine(_ note: String?) -> Int? {
        guard let note, let i = ["初","二","三","四","五","上"].firstIndex(where: { note.contains($0) }) else { return nil }
        return i+1
    }

    static func primary(_ blocks: [AiReportBlock]) -> Int? {
        blocks.firstIndex { block in
            guard let items = block.items, !items.isEmpty else { return false }
            switch block.source {
            case "xiaoliuren":
                return block.title == "小六壬推演链" && items.count == 3 && items.allSatisfy { palaces.contains($0.value) }
            case "daliuren":
                return block.title == "六壬天地盘" && items.count == 12 &&
                    Set(items.map(\.label)) == Set("子丑寅卯辰巳午未申酉戌亥".map(String.init))
            case "meihua":
                return block.title == "梅花本卦、互卦与变卦" && items.count == 3 && items.allSatisfy { lines($0.detail).count == 6 }
            case "tarot": return block.kind == "cards"
            case "liuyao": return block.kind == "hexagram" && items.count == 6
            default: return false
            }
        }
    }
}

struct ChartBlocks: View {
    let blocks: [AiReportBlock]
    var covered = false
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let index = PlatePresentation.primary(blocks) {
                let block = blocks[index]
                if let items = block.items {
                    Group {
                        switch block.source {
                        case "xiaoliuren": SmallSixBoard(items: items, blocks: blocks)
                        case "daliuren": GreatSixBoard(items: items, blocks: blocks)
                        case "meihua": PlumBoard(items: items, blocks: blocks, note: block.note)
                        case "liuyao": SixLineBoard(items: items, blocks: blocks)
                        case "tarot": CardSpread(items: items, covered: covered)
                        default: EmptyView()
                        }
                    }
                    .id(items.map { $0.label + $0.value + ($0.detail ?? "") })
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("plate." + block.source)
                }
                DisclosureGroup(L10n.text("核对原始明细")) { raw.padding(.top, 10) }
            } else { raw }
        }
    }
    private var raw: some View {
        let notes = ["排盘时间核对", "采用的地区坐标"]
        let ordered = blocks.filter { !notes.contains($0.title) } + blocks.filter { notes.contains($0.title) }
        return VStack(alignment: .leading, spacing: 14) {
            ForEach(ordered.indices, id: \.self) { i in
                AiReportBlockView(block: ordered[i]).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

private extension View {
    func plateCell(active: Bool) -> some View {
        self.padding(5).frame(maxWidth: .infinity, minHeight: 44)
            .foregroundStyle(active ? Color.textOnBrand : Color.textPrimary)
            .background(active ? Color.brandDefault : Color.bgTertiary, in: .rect(cornerRadius: 10))
            .contentShape(.rect(cornerRadius: 10))
            .accessibilityAddTraits(active ? .isSelected : [])
    }
}

private struct SmallSixBoard: View {
    let items: [AiReportItem]
    let blocks: [AiReportBlock]
    @State private var round = false
    @State private var playback = false
    @State private var frame: Int?
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var source: [AiReportItem] {
        blocks.first { $0.source == "xiaoliuren" && $0.title == "起课依据" }?.items ?? []
    }
    private var steps: [PlatePresentation.Step] {
        let counts = source.prefix(3).enumerated().map { i,item in
            Int(i == 2 ? item.detail ?? "" : item.value) ?? 0
        }
        return PlatePresentation.walk(landings: items.map(\.value), counts: counts)
    }

    var body: some View {
        let path = steps
        let selected = path[frame.flatMap { path.indices.contains($0) ? $0 : nil } ?? (path.count - 1)]
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Picker(L10n.text("推演方式"),selection: $round) {
                    Text(L10n.text("掌诀")).tag(false)
                    Text(L10n.text("圆盘")).tag(true)
                }.pickerStyle(.segmented)
                Button((playback ? L10n.text("跳到落宫") : L10n.text("按步推演"))) {
                    if playback { playback = false; frame = nil }
                    else { frame = 0; playback = true }
                }.buttonStyle(.borderless).frame(minHeight: 44)
            }
            GeometryReader { geo in
                let w = geo.size.width, h = geo.size.height
                let points = (round ? [(160,42),(249,93),(249,195),(160,246),(71,195),(71,93)] :
                                        [(226,162),(226,64),(166,40),(106,56),(106,162),(166,162)]).map { x,y in
                    CGPoint(x: CGFloat(x)*w/320, y: CGFloat(y)*h/288)
                }
                ZStack {
                    SmallSixGuide(round: round)
                    Path { p in p.addLines(points); p.closeSubpath() }
                        .stroke(Color.accentDefault.opacity(0.7),style:.init(lineWidth:1,dash:[3,4]))
                    ForEach(PlatePresentation.palaces.indices,id:\.self) { i in
                        let value = PlatePresentation.palaces[i]
                        let active = value == selected.palace
                        Text(L10n.lookup(value)).font(.subheadline.weight(.medium))
                            .lineLimit(1).minimumScaleFactor(0.55)
                            .frame(width: min(64,w * 0.167),height: min(42,h * 0.14))
                            .foregroundStyle(active ? Color.textOnBrand : Color.textPrimary)
                            .background(active ? Color.brandDefault : Color.bgSecondary,in: .rect(cornerRadius: 9))
                            .overlay { RoundedRectangle(cornerRadius: 9).stroke(Color.accentDefault.opacity(0.5)) }
                            .position(points[i])
                    }
                    Text(L10n.lookup(items[selected.stage].label) + (selected.count > 0 ? " · \(selected.count)" : ""))
                        .font(.caption.bold()).foregroundStyle(Color.accentDefault)
                        .position(x: w/2,y: h * (round ? 0.5 : 0.85))
                }
                .accessibilityElement(children:.ignore)
                .accessibilityLabel(L10n.lookup(items[selected.stage].label) + " · " + L10n.lookup(selected.palace))
            }.aspectRatio(320.0/288,contentMode:.fit).frame(maxWidth:390).frame(maxWidth:.infinity)
            HStack(spacing:6) {
                ForEach(items.indices,id:\.self) { i in
                    Button {
                        playback = false
                        frame = path.lastIndex { $0.stage == i }
                    } label: {
                        VStack {
                            Text(L10n.lookup(items[i].label)).font(.caption)
                            Text(L10n.lookup(items[i].value)).font(.headline)
                            if source.indices.contains(i) { Text(L10n.lookup(source[i].value)).font(.caption).monospacedDigit() }
                        }.plateCell(active:selected.stage == i)
                    }.buttonStyle(.plain)
                }
            }
            Text(L10n.text("落宫") + " · " + L10n.lookup(items[2].value)).font(.headline)
            if let notes = blocks.first(where: { $0.title == "落宫释义" })?.items {
                Text(notes.prefix(3).map { L10n.lookup($0.label) + " " + L10n.lookup($0.value) }.joined(separator: " · ")).font(.footnote)
                if notes.count > 3 {
                    DisclosureGroup(L10n.text("传统释义与诗诀")) {
                        ForEach(3..<notes.count,id:\.self) { index in Text(notes[index].value).textSelection(.enabled) }
                    }
                }
            }
        }
        .sensoryFeedback(.selection,trigger:selected.stage)
        .onChange(of:reduced) { _, value in if value { playback = false; frame = nil } }
        .task(id:playback) {
            guard playback else { return }
            if !reduced {
                for i in path.indices.dropFirst() {
                    let delay = path[i].stage == path[i-1].stage ? 120 : 240
                    do { try await Task.sleep(for:.milliseconds(delay)) } catch { return }
                    frame = i
                }
            }
            frame = nil
            playback = false
        }
    }
}

private struct SmallSixGuide: View {
    let round: Bool
    var body: some View {
        Canvas { context,size in
            context.scaleBy(x:size.width/320,y:size.height/288)
            let ink = Color.accentDefault.opacity(0.6)
            if round {
                for radius in [127.0,119,75,59] {
                    let circle = Path(ellipseIn:CGRect(x:160-radius,y:144-radius,width:radius*2,height:radius*2))
                    context.stroke(circle,with:.color(ink),lineWidth:1)
                }
                context.translateBy(x:160,y:144)
                for i in 0..<60 {
                    context.stroke(Path { p in
                        p.move(to:CGPoint(x:0,y:-118)); p.addLine(to:CGPoint(x:0,y:i % 5 == 0 ? -108 : -114))
                    },with:.color(ink),lineWidth:1)
                    context.rotate(by:.degrees(6))
                }
            } else {
                let hand = Path { p in
                    p.move(to:.init(x:72,y:277))
                    p.addCurve(to:.init(x:24,y:161),control1:.init(x:71,y:246),control2:.init(x:24,y:234))
                    p.addLine(to:.init(x:25,y:122))
                    p.addCurve(to:.init(x:61,y:127),control1:.init(x:26,y:95),control2:.init(x:60,y:92))
                    p.addQuadCurve(to:.init(x:77,y:160),control:.init(x:68,y:185))
                    for (x, top) in [(78.0,30.0),(139,8),(200,38)] {
                        p.addLine(to:.init(x:x,y:top+27))
                        p.addCurve(to:.init(x:x+52,y:top+27),control1:.init(x:x,y:top-10),control2:.init(x:x+52,y:top-10))
                        p.addLine(to:.init(x:x+52,y:x == 200 ? 184:144))
                        if x != 200 { p.addQuadCurve(to:.init(x:x+61,y:144),control:.init(x:x+57,y:159)) }
                    }
                    p.addCurve(to:.init(x:288,y:198),control1:.init(x:296,y:128),control2:.init(x:323,y:155))
                    p.addCurve(to:.init(x:219,y:279),control1:.init(x:253,y:245),control2:.init(x:260,y:249))
                }
                context.fill(hand,with:.color(Color.bgElevated))
                context.stroke(hand,with:.color(ink),lineWidth:1.5)
                for x in [42.0,104,166,226] {
                    for y in [101.0,119] {
                        let baseline = y+(x == 42 ? 44:0)
                        context.stroke(Path { p in
                            p.move(to:.init(x:x-11,y:baseline))
                            p.addQuadCurve(to:.init(x:x+11,y:baseline),control:.init(x:x,y:baseline-4))
                        },with:.color(ink),lineWidth:1)
                    }
                }
            }
        }.accessibilityHidden(true)
    }
}

private struct GreatSixBoard: View {
    let items: [AiReportItem]
    let blocks: [AiReportBlock]
    @State private var selected = ""
    private let order = "巳午未申辰酉卯戌寅丑子亥".map(String.init)
    private let slots = [0,1,2,3,4,7,8,11,12,13,14,15]
    private var stages: [[String]] { blocks.first { $0.title == "三传" }?.rows?.filter { $0.count >= 5 } ?? [] }
    private var lessons: [[String]] { blocks.first { $0.title == "四课" }?.rows?.filter { $0.count >= 4 } ?? [] }
    private var focus: AiReportItem {
        items.first { $0.value == (selected.isEmpty ? stages.first?[1] ?? "" : selected) } ?? items[0]
    }
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            Text(L10n.text("六壬天地盘")).font(AppTypography.section)
            GeometryReader { geo in
                let side = geo.size.width / 4
                ForEach(order.indices,id:\.self) { i in
                    if let item = items.first(where: { $0.label == order[i] }) {
                        Button { selected = item.value } label: {
                            VStack(spacing:1) {
                                Text(L10n.lookup(item.detail?.components(separatedBy:" · ").first ?? "")).font(.caption)
                                HStack(spacing:4) {
                                    Text(item.value).font(.headline)
                                    Text(item.label).font(.caption)
                                }
                            }
                            .lineLimit(1).minimumScaleFactor(0.6)
                            .frame(width:side-14,height:side-14).plateCell(active:item.value == focus.value)
                        }
                        .buttonStyle(.plain).frame(width:side-4,height:side-4)
                        .position(x:side * (CGFloat(slots[i] % 4)+0.5),y:side * (CGFloat(slots[i] / 4)+0.5))
                    }
                }
                VStack(spacing:5) {
                    Text(L10n.text("天盘") + " " + focus.value + " · " + L10n.text("地盘") + " " + focus.label).font(.caption)
                    Text(focus.detail ?? "").font(.headline)
                }
                .minimumScaleFactor(0.7).frame(width:side*2-10,height:side*2-10)
                .position(x:side*2,y:side*2)
            }.aspectRatio(1,contentMode:.fit).frame(maxWidth:440).frame(maxWidth:.infinity)
            if let facts = blocks.first(where: { $0.source == "daliuren" && $0.title == "起课依据" }) {
                if let note = facts.note { Text(note).font(.callout) }
                if let term = facts.items?.dropFirst().first {
                    Text(L10n.text("月将") + " · " + term.value + " " + (term.detail ?? "")).font(.caption)
                }
            }
            row("三传",data:stages,branch:1)
            row("四课",data:lessons,branch:2)
        }.sensoryFeedback(.selection,trigger:focus.value)
    }

    @ViewBuilder private func row(_ title:String, data:[[String]], branch:Int) -> some View {
        if !data.isEmpty {
            Text(L10n.lookup(title)).font(.subheadline.bold())
            HStack(spacing:5) {
                ForEach(data.indices,id:\.self) { i in
                    let values = data[i]
                    Button { selected = values[branch] } label: {
                        VStack(spacing:3) {
                            Text(L10n.lookup(String(values[0].prefix(2)))).font(.caption)
                            if branch == 1 {
                                Text((values[4] == "-" ? "" : values[4]) + values[1]).font(.headline)
                                Text(values[2] + " · " + values[3]).font(.caption2)
                            } else {
                                Text(values[2] + " / " + values[3]).font(.headline)
                                Text(values[1]).font(.caption2)
                            }
                        }.plateCell(active:focus.value == values[branch])
                    }.buttonStyle(.plain)
                }
            }
        }
    }
}

private struct PlumBoard: View {
    let items: [AiReportItem]
    let blocks: [AiReportBlock]
    let note: String?
    @State private var index = 0
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let current = items[index]
        VStack(alignment:.leading,spacing:14) {
            Text(L10n.text("梅花易数")).font(AppTypography.section)
            if let note { Text(note).font(.subheadline).foregroundStyle(.secondary) }
            HStack(spacing:6) {
                ForEach(items.indices,id:\.self) { position in
                    let item = items[position]
                    Button { index = position } label: {
                        VStack(spacing:12) {
                            Text(L10n.lookup(item.label)).font(.caption)
                            VStack(spacing:6) {
                                let lines = PlatePresentation.lines(item.detail)
                                ForEach(lines.indices,id:\.self) { i in
                                    let moving = item.label == "本卦" && 6-i == PlatePresentation.movingLine(note)
                                    YaoLine(solid:lines[i]).foregroundStyle(moving ? Color.orange : (position == index ? Color.textOnBrand : Color.textPrimary))
                                }
                            }.padding(.horizontal,5)
                            Text(item.value).font(.subheadline.bold())
                        }.padding(.vertical,8).plateCell(active:index == position)
                    }.buttonStyle(.plain)
                }
            }
            if let roles = blocks.first(where: { $0.title == "体用关系" }) {
                ForEach(roles.items ?? [],id:\.label) { item in
                    LabeledContent(L10n.lookup(item.label),value:item.value + " · " + (item.detail ?? ""))
                }
                if let note = roles.note { Text(note).foregroundStyle(Color.accentDefault) }
            }
            VStack(alignment:.leading,spacing:7) {
                Text(current.value + " · " + (current.detail ?? "")).font(.headline)
                if let row = blocks.first(where: { $0.title == "阶段推演" })?.rows?.first(where: { $0.count >= 4 && $0[1] == current.label }) {
                    Text(row[0] + " · " + row[3])
                }
                if let poem = blocks.first(where: { $0.title == "卦辞与象辞" })?.rows?.first(where: { $0.count >= 4 && $0[0] == current.label }) {
                    Text(poem[2])
                    Text(poem[3])
                }
            }.font(.callout).textSelection(.enabled).id(index).transition(.opacity)
        }.animation(reduced ? nil : AppMotion.selection,value:index)
            .sensoryFeedback(.selection,trigger:index)
    }
}

private struct YaoLine: View {
    let solid: Bool
    var body: some View {
        HStack(spacing:7) {
            Capsule().frame(height:5)
            if !solid { Capsule().frame(height:5) }
        }
        .accessibilityElement(children:.ignore)
        .accessibilityLabel((solid ? L10n.text("阳爻") : L10n.text("阴爻")))
    }
}

private struct SixLineBoard: View {
    let items: [AiReportItem]
    let blocks: [AiReportBlock]
    @State private var index = 5
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            Text(L10n.text("六爻盘面")).font(AppTypography.section)
            if let names = blocks.first(where: { $0.title == "本卦与变卦" })?.items {
                ForEach(names,id:\.label) { item in
                    LabeledContent(L10n.lookup(item.label),value:item.value)
                }
            }
            ForEach(items.indices,id:\.self) { i in
                let line = items[i]
                Button { index = i } label: {
                    HStack(spacing:9) {
                        Text(line.label).font(.subheadline.bold())
                        YaoLine(solid:!line.label.contains("六")).frame(maxWidth:62)
                        Text(line.value).font(.caption)
                        Spacer()
                        if let detail = line.detail, detail.contains("动") { Text(L10n.text("动")).font(.caption.bold()) }
                    }.plateCell(active:index == i)
                }.buttonStyle(.plain)
            }
            let focus = items[index]
            Text(focus.label + " · " + (focus.detail ?? "")).font(.headline)
            if let detail = blocks.first(where: { $0.title == "原卦逐爻详查" })?.rows?.first(where: { $0.first == focus.label }) {
                Text(detail.dropFirst().filter { $0 != "—" }.joined(separator:" · ")).font(.footnote)
            }
            if let coins = blocks.first(where: { $0.title == "六次投币" })?.rows, coins.indices.contains(5-index) {
                Text(coins[5-index].joined(separator:" · ")).font(.footnote).foregroundStyle(Color.accentDefault)
            }
        }.sensoryFeedback(.selection,trigger:index)
    }
}

private struct CardSpread: View {
    let items: [AiReportItem]
    @State private var revealed: Set<Int>
    @State private var focus: Int?
    @Environment(\.accessibilityReduceMotion) private var reduced

    init(items: [AiReportItem], covered: Bool) {
        self.items = items
        _revealed = State(initialValue:covered ? [] : Set(items.indices))
        _focus = State(initialValue:covered ? nil : 0)
    }

    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Text(L10n.text("本次牌阵") + " · \(items.count)").font(AppTypography.section)
                Spacer()
                AiCastSoundButton()
                Button((revealed.count == items.count ? L10n.text("重看这组牌") : L10n.text("全部翻开"))) {
                    if revealed.count == items.count { revealed = []; focus = nil }
                    else { AiCastSound.shared.play(.flip); revealed = Set(items.indices); focus = 0 }
                }.buttonStyle(.borderless)
            }
            LazyVGrid(columns:[GridItem(.adaptive(minimum:84),spacing:8)],spacing:12) {
                ForEach(items.indices,id:\.self) { i in
                    Button {
                        if !revealed.contains(i) { AiCastSound.shared.play(.flip) }
                        withAnimation(reduced ? nil : AppMotion.reveal) {
                            _ = revealed.insert(i)
                            focus = i
                        }
                    } label: {
                        VStack(spacing:5) {
                            Text(L10n.lookup(items[i].label)).font(.caption).foregroundStyle(Color.textSecondary)
                            TarotCard(item:items[i],open:revealed.contains(i),selected:i == focus)
                        }
                    }.buttonStyle(AiExperiencePressStyle())
                    .accessibilityAddTraits(i == focus ? .isSelected : [])
                }
            }
            if let focus, items.indices.contains(focus) {
                let current = items[focus]
                Text(current.label + " · " + current.value).font(.headline)
                Text((current.detail ?? "").components(separatedBy:" · ").map(L10n.lookup).joined(separator:" · ")).font(.footnote)
            } else {
                Text(L10n.text("点击背面翻开，重看时仍是同一组牌。")).font(.footnote).foregroundStyle(.secondary)
            }
        }.sensoryFeedback(.selection,trigger:focus)
    }
}

private struct TarotCard: View {
    let item: AiReportItem
    let open: Bool
    let selected: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var reversed: Bool { item.detail?.hasPrefix("逆位") == true }
    private var symbol: String {
        guard open else { return "sparkles" }
        if item.value.contains("星币") { return "star.circle" }
        if item.value.contains("权杖") { return "wand.and.stars" }
        if item.value.contains("圣杯") { return "wineglass" }
        if item.value.contains("宝剑") { return "shield" }
        return ["月亮":"moon.stars","太阳":"sun.max","恶魔":"flame","世界":"globe","高塔":"building.columns","星星":"star","正义":"scalemass","命运之轮":"circle.hexagongrid"][item.value] ?? "sparkles"
    }
    var body: some View {
        VStack(spacing:10) {
            Image(systemName:symbol).font(.title)
                .rotationEffect(.degrees(open && reversed ? 180:0))
                .frame(width:54,height:54)
                .overlay { Circle().stroke(style:.init(lineWidth:1,dash:[1,3])) }
                .overlay { Circle().stroke().padding(-4) }
            Text(open ? item.value : L10n.text("翻牌")).font(.subheadline.bold())
            if open { Text((reversed ? L10n.text("逆位") : L10n.text("正位"))).font(.caption) }
        }
        .padding(6).frame(maxWidth:.infinity,minHeight:150)
        .foregroundStyle(open ? Color.accentDefault : Color.textOnBrand)
        .background(open ? Color.bgElevated : Color.brandDefault,in:.rect(cornerRadius:12))
        .overlay { RoundedRectangle(cornerRadius:12).stroke(selected ? Color.accentDefault : .clear,lineWidth:2) }
        .rotation3DEffect(.degrees(reduced || open ? 0 : 360),axis:(0,1,0))
        .accessibilityElement(children:.combine)
    }
}

struct AiShuffleDeck: View {
    let shuffling: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        ZStack {
            ForEach(-2...2, id: \.self) { i in
                ZStack {
                    RoundedRectangle(cornerRadius: 8).fill(Color.brandDefault.gradient)
                    RoundedRectangle(cornerRadius: 5).stroke(Color.accentDefault).padding(4)
                    Circle().stroke(Color.accentDefault, style: .init(lineWidth: 1, dash: [2, 3])).padding(9)
                    Image(systemName: "sparkles").foregroundStyle(Color.textOnBrand)
                }
                .frame(width: 69, height: 96)
                .rotationEffect(.degrees(Double(i) * 9), anchor: .bottom)
                .phaseAnimator([0, 1, 0], trigger: shuffling && !reduced) { card, phase in
                    let spread = shuffling && !reduced ? CGFloat(phase) : 0
                    card.offset(x: CGFloat(i) * (17 + 16 * spread),
                                y: i.isMultiple(of: 2) ? -10 * spread : 10 * spread)
                } animation: { _ in .easeInOut(duration: 0.18) }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 132)
        .accessibilityHidden(true)
    }
}

struct AiCastSoundButton: View {
    @ObservedObject private var audio = AiCastSound.shared

    var body: some View {
        Button {
            audio.enabled.toggle()
        } label: {
            Image(systemName: audio.enabled ? "speaker.wave.2" : "speaker.slash")
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel((audio.enabled ? L10n.text("关闭音效") : L10n.text("开启音效")))
    }
}

/// Short mono PCM effects, generated locally from the casting tool's coin and paper cues.
@MainActor final class AiCastSound: ObservableObject {
    static let shared = AiCastSound()
    enum Effect { case coins, shuffle, flip }
    @Published var enabled = true { didSet { if !enabled { player?.stop() } } }
    private var player: AVAudioPlayer?

    func play(_ effect: Effect) {
        guard enabled else { return }
        let session = AVAudioSession.sharedInstance()
        // Leave an active voice session and the device's mute switch in control.
        if session.category == .soloAmbient { try? session.setCategory(.ambient) }
        guard session.category == .ambient else { return }
        player = try? AVAudioPlayer(data: Self.wave(effect))
        player?.play()
    }

    static func wave(_ effect: Effect) -> Data {
        let rate = 22050
        var track = [Double](repeating: 0, count: rate / 2)
        func pulse(_ start: Double, _ duration: Double, _ hz: Double, _ volume: Double, paper: Bool = false) {
            let first = Int(start * Double(rate))
            let length = Int(duration * Double(rate))
            var filtered = 0.0
            for i in 0..<length where first + i < track.count {
                let progress = Double(i) / Double(length)
                let envelope = min(1, progress * (paper ? 7 : 85)) * exp(-6 * progress)
                if paper {
                    let alpha = hz * (1 - 0.54 * progress) / Double(rate)
                    filtered += (Double.random(in: -1...1) - filtered) * alpha
                } else {
                    filtered = sin(2 * .pi * hz * Double(i) / Double(rate))
                }
                track[first+i] += filtered * volume * envelope
            }
        }
        switch effect {
        case .coins:
            for (i, hz) in [1370.0, 1630, 1490].enumerated() {
                let hit = 0.18 + 0.03 * Double(i)
                pulse(hit, 0.23, hz, 0.075)
                pulse(hit, 0.09, hz * 2.37, 0.04)
                pulse(hit + 0.052, 0.11, hz * 0.97, 0.026)
            }
        case .shuffle:
            for i in 0..<9 { pulse(Double(i) * 0.037, 0.095, 2450 + Double(i) * 180, 0.26, paper: true) }
            pulse(0.39, 0.092, 318, 0.1)
        case .flip:
            pulse(0, 0.16, 3500, 0.28, paper: true)
            pulse(0.13, 0.075, 395, 0.08)
        }
        let pcm = track.map { Int16(max(-1, min(1, $0)) * 32767).littleEndian }
        let bytes = UInt32(pcm.count * 2)
        // RIFF, PCM, mono, 16 bits.
        let header: [UInt32] = [0x46464952, 36 + bytes, 0x45564157, 0x20746D66, 16,
                                0x00010001, UInt32(rate), UInt32(rate * 2), 0x00100002, 0x61746164, bytes]
        var file = header.withUnsafeBytes { Data($0) }
        pcm.withUnsafeBytes { file.append(contentsOf: $0) }
        return file
    }
}
