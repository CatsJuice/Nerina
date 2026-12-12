import AppKit
import ImageIO
import SwiftUI

private let seaGlass = Color(red: 0.39, green: 0.88, blue: 0.81)
private let panelColor = Color(red: 0.105, green: 0.118, blue: 0.13)

private struct LiveSurface: NSViewRepresentable {
    let surface: NSView
    func makeNSView(context: Context) -> NSView { surface }
    func updateNSView(_ nsView: NSView, context: Context) {}
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView, context: Context) -> CGSize? {
        guard let w = proposal.width, let h = proposal.height else { return nil }
        return CGSize(width: w, height: h)
    }
}

private struct ToolStyle: ButtonStyle {
    var active = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(active ? seaGlass : Color.white.opacity(0.88))
            .padding(.horizontal, 9).frame(height: 29)
            .background(Color.white.opacity(configuration.isPressed ? 0.18 : 0.065), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
    }
}

struct Studio: View {
    @ObservedObject var store: Store
    let preview: NSView
    @State private var tab = 0
    @State private var expanded: Int?
    @State private var selected: UUID?
    @State private var dragOrigin: Decoration?
    @State private var selectedLamp: UUID?
    @State private var lampOrigin: Lamp?
    @State private var aiming = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                toolbar.frame(height: 62)
                LiveSurface(surface: preview)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 13))
                    .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(.white.opacity(0.09)).allowsHitTesting(false))
                    .accessibilityLabel("水族箱实时预览")
                    .accessibilityHint("拖动旋转，滚动缩放。也可以在造景中调整视角。")
                footer.frame(height: 47)
            }
            .padding(.horizontal, 16)
            .background(Color(red: 0.056, green: 0.066, blue: 0.076))
            Rectangle().fill(.white.opacity(0.08)).frame(width: 1)
            inspector.frame(width: 324).background(panelColor)
        }
        .tint(seaGlass)
        .preferredColorScheme(.dark)
    }

    private var toolbar: some View {
        HStack(spacing: 9) {
            Image(systemName: "fish.fill").font(.system(size: 21)).symbolRenderingMode(.hierarchical)
                .foregroundStyle(seaGlass)
            Text("Nerina").font(.system(size: 21, weight: .semibold, design: .rounded))
            Divider().frame(height: 17).padding(.horizontal, 6)
            Menu {
                Button("雨林沉木") { store.preset(0) }
                Button("青龙石景") { store.preset(1) }
                Button("珊瑚礁缸") { store.preset(2) }
                Button("暮光斗鱼") { store.preset(3) }
                Divider()
                Button("从空缸开始") { store.preset(4); tab = 1 }
            } label: {
                Label("场景预设", systemImage: "square.stack.3d.up")
            }
            .menuStyle(.borderlessButton).fixedSize().help("用预设替换当前场景")
            Spacer()
            Button { store.settings.paused.toggle() } label: {
                Image(systemName: store.settings.paused ? "play.fill" : "pause.fill").frame(width: 15)
            }
            .buttonStyle(ToolStyle(active: store.settings.paused))
            .help(store.settings.paused ? "继续播放" : "暂停播放")
            .accessibilityLabel(store.settings.paused ? "继续播放" : "暂停播放")
            .keyboardShortcut(.space, modifiers: [])
            Button { store.snapshot() } label: { Image(systemName: "camera").frame(width: 15) }
                .buttonStyle(ToolStyle()).help("导出当前画面为 PNG").accessibilityLabel("导出 PNG")
            Divider().frame(height: 17).padding(.horizontal, 5)
            Toggle("桌面壁纸", isOn: $store.settings.wallpaper)
                .toggleStyle(.switch).controlSize(.small).font(.system(size: 13, weight: .medium))
                .help("将水族箱放在桌面图标下方")
        }
    }

    private var footer: some View {
        HStack(spacing: 9) {
            Circle().fill(store.settings.paused ? Color.orange : seaGlass).frame(width: 6, height: 6)
            if store.settings.paused {
                Text("已暂停")
            } else {
                Text(store.stats).monospacedDigit().lineLimit(1).minimumScaleFactor(0.85)
            }
            Spacer(minLength: 6)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    Label("拖动旋转", systemImage: "move.3d")
                    Label("滚动缩放", systemImage: "magnifyingglass")
                }.foregroundStyle(.white.opacity(0.61)).fixedSize()
                EmptyView()
            }.layoutPriority(-1)
            Button { store.faceTank() } label: { Label("正视 16:9", systemImage: "rectangle") }
                .buttonStyle(.plain).fixedSize().help("镜头正对玻璃，显示 16:9 缸体与完整灯架")
            Button { store.resetCamera() } label: { Label("复位视角", systemImage: "arrow.counterclockwise") }
                .buttonStyle(.plain).padding(.leading, 5).help("恢复初始视角")
        }
        .font(.system(size: 12)).foregroundStyle(.white.opacity(0.7))
    }

    private var inspector: some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                Text("水族箱").font(.system(size: 17, weight: .semibold))
                Spacer()
                Button { store.openScene() } label: { Label("载入", systemImage: "folder") }
                    .keyboardShortcut("o").help("从文件载入场景")
                Button { store.saveScene() } label: { Label("保存", systemImage: "square.and.arrow.down") }
                    .keyboardShortcut("s").help("另存场景文件")
            }
            .buttonStyle(ToolStyle()).frame(height: 62)
            .padding(.horizontal, 18)
            Picker("设置分类", selection: $tab) {
                Text("鱼群").tag(0)
                Text("造景").tag(1)
                Text("灯光").tag(2)
                Text("环境").tag(3).help("缸外背景、水位和水色")
                Text("性能").tag(4)
            }
            .pickerStyle(.segmented).labelsHidden().padding(.horizontal, 16).padding(.bottom, 10)
            ScrollView {
                VStack(spacing: 17) {
                    switch tab {
                    case 0: school
                    case 1: habitat
                    case 2: lighting
                    case 3: water
                    default: performance
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 17).padding(.top, 7).padding(.bottom, 20)
            }
            .id(tab)
        }
    }

    private func heading(_ text: String, detail: String = "") -> some View {
        HStack {
            Text(text).font(.system(size: 13, weight: .semibold))
            Spacer()
            if !detail.isEmpty { Text(detail).font(.system(size: 12).monospacedDigit()).foregroundStyle(.secondary) }
        }
    }

    private func speciesGroup(_ name: String, range: Range<Int>) -> some View {
        VStack(spacing: 6) {
            heading(name, detail: "共 \(store.settings.counts[range].reduce(0, +)) 尾")
            VStack(spacing: 0) {
                ForEach(range, id: \.self) { i in
                    if i > range.lowerBound { Divider().padding(.leading, 58) }
                    fishRow(i)
                }
            }
        }
    }

    @ViewBuilder private var school: some View {
        speciesGroup("淡水鱼", range: 8..<16)
        Divider()
        speciesGroup("海水鱼", range: 0..<8)
        Divider()
        VStack(spacing: 10) {
            heading("游动")
            dial("游速", $store.settings.speed, 0.1...2, unit: "×")
            dial("集群程度", $store.settings.schooling, 0...1)
        }
    }

    private func fishRow(_ i: Int) -> some View {
        let names = ["小丑鱼", "蓝吊", "黄金吊", "皇帝神仙", "镰鱼", "蓝绿雀鲷", "珊瑚美人", "邦盖天竺鲷",
                     "锦鲤", "琉金金鱼", "霓虹灯鱼", "神仙鱼", "七彩神仙", "孔雀鱼", "暹罗斗鱼", "斑马鱼"]
        let english = ["Ocellaris clownfish", "Blue tang", "Yellow tang", "Emperor angelfish",
                       "Moorish idol", "Blue-green chromis", "Coral beauty", "Banggai cardinalfish",
                       "Koi", "Fantail goldfish", "Neon tetra", "Freshwater angelfish",
                       "Red turquoise discus", "Fancy guppy", "Siamese fighting fish", "Zebra danio"]
        let count = store.settings.counts[i]
        let isOpen = expanded == i
        return VStack(spacing: 0) {
            HStack(spacing: 6) {
                Button {
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.18)) { expanded = isOpen ? nil : i }
                } label: {
                    HStack(spacing: 9) {
                        FishIcon(kind: i).frame(width: 49, height: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(names[i]).font(.system(size: 13, weight: .medium))
                            Text(english[i]).font(.system(size: 10.5)).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
                            .rotationEffect(.degrees(isOpen ? 90 : 0)).foregroundStyle(.secondary)
                    }
                    .frame(height: 51)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).help("调整\(names[i])的体型、游速和游动高度")
                .opacity(count == 0 ? 0.56 : 1)
                HStack(spacing: 0) {
                    counterButton("minus", label: "减少\(names[i])", disabled: count == 0) {
                        store.settings.counts[i] = max(0, count - 1)
                    }
                    Text("\(count)").font(.system(size: 13, weight: .medium).monospacedDigit())
                        .frame(width: 23).accessibilityLabel("\(names[i])\(count)尾")
                    counterButton("plus", label: "增加\(names[i])", disabled: count >= 16) {
                        store.settings.counts[i] = min(16, count + 1)
                    }
                }
                .background(.white.opacity(0.064), in: RoundedRectangle(cornerRadius: 8))
                .padding(.leading, 5)
            }
            if isOpen {
                VStack(spacing: 8) {
                    dial("体型", $store.settings.sizes[i], 0.5...1.6, unit: "×")
                    dial("游速", $store.settings.paces[i], 0.4...1.6, unit: "×")
                    dial("游动高度", $store.settings.depths[i], -1...1).help("向左靠近缸底，向右靠近水面")
                }.padding(.bottom, 10)
            }
        }
    }

    private func counterButton(_ icon: String, label: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 11, weight: .medium))
                .frame(width: 28, height: 28).contentShape(Rectangle())
        }
        .buttonStyle(.plain).buttonRepeatBehavior(.enabled).disabled(disabled)
        .accessibilityLabel(label)
    }

    private let decorationNames = ["鹿角珊瑚", "盘状珊瑚", "海葵", "海扇", "脑珊瑚", "水草", "活石", "沉木", "铁皇冠", "红叶水草"]
    private let decorationIcons = ["point.3.connected.trianglepath.dotted", "square.3.layers.3d", "sun.max.fill",
                                   "fanblades.fill", "circle.hexagongrid.fill", "leaf.fill", "mountain.2.fill",
                                   "tree.fill", "leaf.circle.fill", "camera.macro"]
    private let decorationColors: [Color] = [.pink, .orange, .yellow, .purple, .mint, .green, .gray, .brown, .teal, .red]

    private var chosen: Decoration? {
        store.settings.extras.first { $0.id == selected } ?? store.settings.extras.last
    }

    private func addDecoration(_ kind: Int) {
        let pieces = store.settings.extras
        guard pieces.count < 24 else { return }
        // Leave enough room to select the new piece even when many have been added.
        let spots = [0.48, -0.48, 1.44, -1.44].flatMap { z in
            [0.0, -1.65, 1.65, -3.3, 3.3, -4.95, 4.95].map { x in CGPoint(x: x, y: z) }
        }
        let site = spots.first { point in
            pieces.allSatisfy { hypot($0.x - point.x, $0.z - point.y) > 0.94 }
        } ?? CGPoint(x: Double.random(in: -3...3), y: 0)
        let item = Decoration(kind: kind, x: site.x, z: site.y, size: 1, rotation: 0, seed: Int.random(in: 1...999999))
        store.settings.extras.append(item)
        selected = item.id
    }

    private func parameter(_ item: Decoration, _ key: WritableKeyPath<Decoration, Double>) -> Binding<Double> {
        Binding(get: {
            (store.settings.extras.first { $0.id == item.id } ?? item)[keyPath: key]
        }, set: { value in
            guard let i = store.settings.extras.firstIndex(where: { $0.id == item.id }) else { return }
            store.settings.extras[i][keyPath: key] = value
        })
    }

    private var placement: some View {
        VStack(spacing: 10) {
            HStack(spacing: 9) {
                Text("手动造景").fontWeight(.semibold)
                Text("\(store.settings.extras.count) / 24").monospacedDigit().font(.caption).foregroundStyle(.secondary)
                Spacer()
                Menu {
                    ForEach(decorationNames.indices, id: \.self) { kind in
                        Button { addDecoration(kind) } label: {
                            Label(decorationNames[kind], systemImage: decorationIcons[kind])
                        }
                    }
                } label: {
                    Label("添加", systemImage: "plus.circle.fill")
                }
                .menuStyle(.borderlessButton).fixedSize().disabled(store.settings.extras.count >= 24)
                .help("从十种造景素材中选择")
            }
            GeometryReader { geo in
                let w = max(1, geo.size.width - 34)
                let h = max(1, geo.size.height - 34)
                ZStack {
                    SeabedGrid()
                    if store.settings.extras.isEmpty {
                        VStack(spacing: 6) {
                            Image(systemName: "square.3.layers.3d").font(.system(size: 18))
                            Text("添加装饰后，拖动图标摆放")
                        }
                        .font(.callout).foregroundStyle(.white.opacity(0.65))
                    }
                    ForEach(store.settings.extras) { item in
                        marker(item, w: w, h: h)
                    }
                }
                .coordinateSpace(name: "seabed")
            }
            .frame(height: 158)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.09)).allowsHitTesting(false))

            if let item = chosen {
                HStack(spacing: 6) {
                    // A second way to select an item when two share a location.
                    Menu {
                        ForEach(Array(store.settings.extras.enumerated()), id: \.element.id) { i, piece in
                            Button("\(i + 1) · \(decorationNames[piece.kind])") { selected = piece.id }
                        }
                    } label: {
                        Label(decorationNames[item.kind], systemImage: decorationIcons[item.kind])
                    }.fixedSize().help("切换选中的装饰")
                    Spacer(minLength: 0)
                    Text(String(format: "X %.1f  Z %.1f", item.x, item.z))
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary).lineLimit(1)
                    Button {
                        store.settings.extras.removeAll { $0.id == item.id }
                        selected = nil
                    } label: { Image(systemName: "trash") }
                        .buttonStyle(ToolStyle()).help("移除这件装饰").accessibilityLabel("移除\(decorationNames[item.kind])")
                }
                dial("大小", parameter(item, \.size), 0.3...2, unit: "×")
                dial("旋转", parameter(item, \.rotation), -180...180, unit: "°")
            }
        }
    }

    private func reposition(_ item: Decoration, w: CGFloat, h: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("seabed"))
            .onChanged { event in
                if selected != item.id { selected = item.id }
                if dragOrigin?.id != item.id { dragOrigin = item }
                guard let start = dragOrigin,
                      let i = store.settings.extras.firstIndex(where: { $0.id == item.id }) else { return }
                var moved = start
                moved.x = min(5.25, max(-5.25, start.x + Double(event.translation.width / w) * 10.5))
                moved.z = min(1.68, max(-1.68, start.z + Double(event.translation.height / h) * 3.36))
                if moved != store.settings.extras[i] { store.settings.extras[i] = moved }
            }
            .onEnded { _ in dragOrigin = nil }
    }

    private func marker(_ item: Decoration, w: CGFloat, h: CGFloat) -> some View {
        let active = chosen?.id == item.id
        let tint = decorationColors[item.kind]
        let diameter = CGFloat(19 + item.size * 4)
        let px = 17 + w * CGFloat((item.x + 5.25) / 10.5)
        let py = 17 + h * CGFloat((item.z + 1.68) / 3.36)
        let label = decorationNames[item.kind]
        return Image(systemName: decorationIcons[item.kind])
            .font(.system(size: 11, weight: .semibold)).foregroundStyle(tint)
            .frame(width: diameter, height: diameter)
            .background(Color(red: 0.07, green: 0.16, blue: 0.2), in: Circle())
            .overlay(Circle().strokeBorder(active ? seaGlass : tint.opacity(0.55), lineWidth: active ? 2 : 1))
            .shadow(color: active ? seaGlass.opacity(0.45) : .clear, radius: 4)
            .frame(width: 28, height: 28).contentShape(Circle())
            .gesture(reposition(item, w: w, h: h))
            .help(label + " · 拖动摆放，下方靠近镜头")
            .accessibilityLabel(decorationNames[item.kind])
            .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { selected = item.id }
            .position(x: px, y: py)
            .zIndex(active ? 1 : 0)
    }

    @ViewBuilder private var habitat: some View {
        placement
        Divider()
        VStack(spacing: 13) {
            HStack {
                heading("整体布局")
                Button { store.shuffle() } label: { Label("重新布景", systemImage: "shuffle") }
                    .buttonStyle(ToolStyle()).fixedSize()
            }
            Picker("布局", selection: $store.settings.layout) {
                Text("雨林沉木").tag(0)
                Text("青龙石景").tag(1)
                Text("珊瑚礁缸").tag(2)
            }.pickerStyle(.segmented).labelsHidden()
            dial("岩石", $store.settings.rocks, 0...1.5)
            dial(store.settings.layout == 2 ? "珊瑚" : "沉木", $store.settings.corals, 0...1.5)
            dial("水草", $store.settings.grass, 0...1.5)
        }
        Divider()
        VStack(spacing: 13) {
            HStack {
                heading("镜头")
                Button { store.resetCamera() } label: { Label("复位", systemImage: "arrow.counterclockwise") }
                    .buttonStyle(ToolStyle()).fixedSize()
            }
            dial("水平旋转", $store.settings.yaw, -45...45, unit: "°")
            dial("俯仰", $store.settings.pitch, -8...23, unit: "°")
            dial("缩放", $store.settings.zoom, 0.75...2.2, unit: "×")
        }
    }

    private var activeLamp: Lamp? {
        store.settings.lamps.first { $0.id == selectedLamp } ?? store.settings.lamps.first
    }

    private func lampProperty<T>(_ lamp: Lamp, _ key: WritableKeyPath<Lamp, T>) -> Binding<T> {
        Binding(get: {
            (store.settings.lamps.first { $0.id == lamp.id } ?? lamp)[keyPath: key]
        }, set: { value in
            guard let i = store.settings.lamps.firstIndex(where: { $0.id == lamp.id }) else { return }
            store.settings.lamps[i][keyPath: key] = value
        })
    }

    private func addLamp() {
        let lamps = store.settings.lamps
        guard lamps.count < 6 else { return }
        var light = Lamp()
        let points = [0.0, -1.1, 1.1].flatMap { z in
            [0.0, -3.1, 3.1, -1.55, 1.55, -4.65, 4.65].map { x in CGPoint(x: x, y: z) }
        }
        let site = points.first { point in
            lamps.allSatisfy { hypot($0.x - point.x, $0.z - point.y) > 1.15 }
        } ?? .zero
        light.x = site.x
        light.z = site.y
        light.targetX = site.x * 0.85
        light.targetZ = site.y * 0.85
        store.settings.lamps.append(light)
        selectedLamp = light.id
        aiming = false
    }

    @ViewBuilder private var lighting: some View {
        VStack(spacing: 10) {
            HStack(spacing: 9) {
                Text("缸顶射灯").fontWeight(.semibold)
                Text("\(store.settings.lamps.count) / 6").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                Spacer()
                Button(action: addLamp) { Label("添加", systemImage: "plus.circle.fill") }
                    .buttonStyle(.plain).foregroundStyle(seaGlass).disabled(store.settings.lamps.count >= 6)
            }
            if let lamp = activeLamp {
                HStack {
                    Text("拖动调节").font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    Picker("拖动调节", selection: $aiming) {
                        Text("灯位").tag(false)
                        Text("照射点").tag(true)
                    }.pickerStyle(.segmented).labelsHidden()
                }
                lampPlan
                lampSelector(lamp)
                lampColors(lamp)
                dial("灯光强度", lampProperty(lamp, \.power), 0...3)
                dial("光锥半角", lampProperty(lamp, \.angle), 10...65, unit: "°")
                dial("灯具高度", lampProperty(lamp, \.y), Tank.lightRange, unit: "")
                if aiming {
                    dial("照射点 X", lampProperty(lamp, \.targetX), -5.4...5.4, unit: "")
                    dial("照射点 Z", lampProperty(lamp, \.targetZ), -1.9...1.9, unit: "")
                } else {
                    dial("灯位 X", lampProperty(lamp, \.x), -5.3...5.3, unit: "")
                    dial("灯位 Z", lampProperty(lamp, \.z), -1.85...1.85, unit: "")
                }
            } else {
                Text("添加射灯后，可拖动灯位和照射点。")
                    .font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        Divider()
        VStack(spacing: 11) {
            heading("环境照明")
            dial("入射角", $store.settings.sunAngle, -55...55, unit: "°")
            dial("环境强度", $store.settings.sunPower, 0...2)
        }
    }

    private func lampSelector(_ lamp: Lamp) -> some View {
        let index = store.settings.lamps.firstIndex(where: { $0.id == lamp.id }) ?? 0
        return HStack {
            Menu {
                ForEach(Array(store.settings.lamps.enumerated()), id: \.element.id) { i, light in
                    Button("射灯 \(i + 1)" + (light.enabled ? "" : " · 已关闭")) { selectedLamp = light.id }
                }
            } label: {
                Label("射灯 \(index + 1)", systemImage: "lightbulb.fill")
            }.fixedSize().help("切换射灯")
            Spacer()
            Toggle("开启", isOn: lampProperty(lamp, \.enabled))
                .toggleStyle(.switch).controlSize(.small)
            Button {
                store.settings.lamps.removeAll { $0.id == lamp.id }
                selectedLamp = nil
            } label: { Image(systemName: "trash") }
                .buttonStyle(ToolStyle()).help("移除射灯").accessibilityLabel("移除射灯")
        }
    }

    private func lampColors(_ lamp: Lamp) -> some View {
        let colors = [[1.0, 1, 1], [1, 0.84, 0.59], [1, 0.47, 0.23], [0.42, 1, 0.85], [0.31, 0.65, 1], [0.78, 0.5, 1]]
        let names = ["日光白", "暖黄", "珊瑚橙", "薄荷绿", "冰蓝", "紫罗兰"]
        let components = lampProperty(lamp, \.rgb)
        let custom = Binding<Color>(get: {
            lampColor(components.wrappedValue)
        }, set: { color in
            guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return }
            components.wrappedValue = [rgb.redComponent, rgb.greenComponent, rgb.blueComponent].map { min(1, max(0, Double($0))) }
        })
        return HStack(spacing: 8) {
            Text("灯色")
            Spacer()
            ForEach(colors.indices, id: \.self) { i in
                Button { components.wrappedValue = colors[i] } label: {
                    Circle().fill(lampColor(colors[i])).frame(width: 18, height: 18).padding(3)
                        .overlay(Circle().stroke(lamp.rgb == colors[i] ? seaGlass : .clear, lineWidth: 1.5))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(names[i]).accessibilityLabel(names[i])
            }
            ColorPicker("自定义灯色", selection: custom, supportsOpacity: false)
                .labelsHidden().controlSize(.small).help("自定义灯色")
        }
    }

    private func lampColor(_ rgb: [Double]) -> Color {
        Color(red: rgb[0], green: rgb[1], blue: rgb[2])
    }

    private var lampPlan: some View {
        GeometryReader { geo in
            let w = max(1, geo.size.width - 34)
            let h = max(1, geo.size.height - 34)
            ZStack {
                SeabedGrid()
                Canvas { canvas, _ in
                    for lamp in store.settings.lamps {
                        let source = lampPoint(lamp, target: false, w: w, h: h)
                        let destination = lampPoint(lamp, target: true, w: w, h: h)
                        let tint = lampColor(lamp.rgb)
                        let radius = CGFloat(16 + lamp.angle * 0.95)
                        if lamp.enabled {
                            let blend = Gradient(colors: [tint.opacity(min(0.6, lamp.power * 0.25)), tint.opacity(0)])
                            let spot = CGRect(x: destination.x - radius, y: destination.y - radius, width: radius*2, height: radius*2)
                            canvas.fill(Path(ellipseIn: spot), with: .radialGradient(blend, center: destination, startRadius: 0, endRadius: radius))
                        }
                        var line = Path()
                        line.move(to: source)
                        line.addLine(to: destination)
                        canvas.stroke(line, with: .color(.white.opacity(lamp.id == activeLamp?.id ? 0.82 : 0.4)),
                                      style: StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
                        let other = aiming ? source : destination
                        let dot = CGRect(x: other.x - 4, y: other.y - 4, width: 8, height: 8)
                        canvas.stroke(Path(ellipseIn: dot), with: .color(.white.opacity(0.8)), lineWidth: 1.4)
                    }
                }
                .allowsHitTesting(false)
                ForEach(Array(store.settings.lamps.enumerated()), id: \.element.id) { i, lamp in
                    lampMarker(i, lamp: lamp, w: w, h: h)
                }
            }.coordinateSpace(name: "lamps")
        }
        .frame(height: 125)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.09)).allowsHitTesting(false))
    }

    private func lampPoint(_ lamp: Lamp, target: Bool, w: CGFloat, h: CGFloat) -> CGPoint {
        let x = target ? lamp.targetX : lamp.x
        let z = target ? lamp.targetZ : lamp.z
        return CGPoint(x: 17 + w * CGFloat(0.5 + x / 10.8), y: 17 + h * CGFloat(0.5 + z / 3.8))
    }

    private func lampMarker(_ i: Int, lamp: Lamp, w: CGFloat, h: CGFloat) -> some View {
        let active = activeLamp?.id == lamp.id
        let tone = lamp.enabled ? lampColor(lamp.rgb) : Color.gray
        let name = "射灯 \(i + 1)" + (aiming ? "照射点" : "灯位")
        return Text("\(i + 1)")
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .foregroundStyle(.white).frame(width: 23, height: 23)
            .background(.black.opacity(0.77), in: Circle())
            .overlay(Circle().strokeBorder(tone, lineWidth: 2.5))
            .frame(width: 30, height: 30)
            .overlay(Circle().strokeBorder(active ? seaGlass : .clear, lineWidth: 1.5))
            .contentShape(Circle())
            .gesture(moveLamp(lamp, w: w, h: h))
            .help(name).accessibilityLabel(name)
            .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { selectedLamp = lamp.id }
            .position(lampPoint(lamp, target: aiming, w: w, h: h))
            .zIndex(active ? 1 : 0)
    }

    private func moveLamp(_ lamp: Lamp, w: CGFloat, h: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("lamps"))
            .onChanged { event in
                if selectedLamp != lamp.id { selectedLamp = lamp.id }
                if lampOrigin?.id != lamp.id { lampOrigin = lamp }
                guard let start = lampOrigin, let i = store.settings.lamps.firstIndex(where: { $0.id == lamp.id }) else { return }
                var moved = start
                let dx = Double(event.translation.width / w) * 10.8
                let dz = Double(event.translation.height / h) * 3.8
                if aiming {
                    moved.targetX = min(5.4, max(-5.4, start.targetX + dx))
                    moved.targetZ = min(1.9, max(-1.9, start.targetZ + dz))
                } else {
                    moved.x = min(5.3, max(-5.3, start.x + dx))
                    moved.z = min(1.85, max(-1.85, start.z + dz))
                }
                if moved != store.settings.lamps[i] { store.settings.lamps[i] = moved }
            }
            .onEnded { _ in lampOrigin = nil }
    }

    @ViewBuilder private var water: some View {
        VStack(spacing: 11) {
            heading("缸外背景")
            HStack(spacing: 8) {
                ForEach(RoomChoice.all) { room in
                    RoomTile(room: room, selection: $store.settings.backdrop)
                }
            }
            dial("背景亮度", $store.settings.roomLight, 0.15...1.6)
            dial("背景虚化", $store.settings.roomBlur, 0...1)
            dial("动态效果", $store.settings.roomMotion, 0...1)
                .help("调节背景中的雨滴、微尘和光晕")
        }
        Divider()
        VStack(spacing: 12) {
            heading("玻璃缸")
            dial("水位", $store.settings.level, Tank.waterRange, unit: "")
            dial("玻璃反光", $store.settings.glass, 0...1.5)
        }
        Divider()
        VStack(spacing: 12) {
            heading("水色")
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 9) {
                palette(0, "清澈", .white, .mint)
                palette(1, "深蓝", .cyan, .blue)
                palette(2, "暖阳", .yellow, .orange)
                palette(3, "月夜", .indigo, .purple)
            }
        }
        Divider()
        VStack(spacing: 13) {
            heading("水下光影")
            dial("亮度", $store.settings.brightness, 0.35...1.7)
            dial("水纹焦散", $store.settings.caustics, 0...2)
            dial("光束", $store.settings.rays, 0...2)
            dial("清澈度", $store.settings.clarity, 0.35...1.8)
        }
        Divider()
        VStack(spacing: 13) {
            heading("水体")
            dial("水流", $store.settings.current, 0...2)
            dial("气泡", $store.settings.bubbles, 0...2)
            dial("悬浮颗粒", $store.settings.particles, 0...2)
        }
    }

    private func palette(_ id: Int, _ name: String, _ top: Color, _ base: Color) -> some View {
        let selected = store.settings.palette == id
        return Button { store.settings.palette = id } label: {
            HStack {
                Circle().fill(LinearGradient(colors: [top, base, base.opacity(0.3)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 21, height: 21)
                Text(name)
                Spacer()
                if selected { Image(systemName: "checkmark").foregroundStyle(seaGlass) }
            }
            .padding(.horizontal, 11).frame(height: 42)
            .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(selected ? seaGlass : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private var performance: some View {
        VStack(spacing: 13) {
            heading("渲染画质")
            Picker("渲染画质", selection: $store.settings.quality) {
                Text("节能").tag(0)
                Text("均衡").tag(1)
                Text("高清").tag(2)
                Text("原生").tag(3)
            }.pickerStyle(.segmented).labelsHidden()
            option("自适应画质", $store.settings.adaptive)
            option("实时阴影", $store.settings.shadows)
        }
        Divider()
        VStack(spacing: 13) {
            heading("帧率上限", detail: "FPS")
            Picker("帧率上限", selection: $store.settings.fps) {
                ForEach([15, 24, 30, 60], id: \.self) { Text("\($0)").tag($0) }
            }.pickerStyle(.segmented).labelsHidden()
            Text("使用电池时，建议选择节能画质和 15 或 24 FPS。")
                .font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
        }
        Divider()
        VStack(spacing: 13) {
            heading("桌面")
            option("在所有显示器上播放", $store.settings.allScreens)
        }
    }

    private func option(_ label: String, _ value: Binding<Bool>) -> some View {
        HStack {
            Text(label)
            Spacer()
            Toggle(label, isOn: value).labelsHidden().toggleStyle(.switch).controlSize(.small)
        }
    }

    private func dial(_ label: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, unit: String = "%") -> some View {
        let number = value.wrappedValue
        let display = unit.isEmpty ? String(format: "%.2f", number) : unit == "×" ? String(format: "%.2f×", number) :
            String(format: "%.0f", number * (unit == "%" ? 100 : 1)) + unit
        return HStack(spacing: 9) {
            Text(label).frame(width: 58, alignment: .leading)
            Slider(value: value, in: range).controlSize(.small).accessibilityLabel(label).accessibilityValue(display)
            Text(display).font(.system(size: 12).monospacedDigit()).foregroundStyle(.secondary)
                .frame(width: 45, alignment: .trailing)
        }.frame(minHeight: 23)
    }
}

// Downsample the room photographs once. The editor never needs the renderer’s full-size textures.
private struct RoomChoice: Identifiable {
    let id: Int
    let title: String
    let image: NSImage?
    let sky: Color
    let shadow: Color
    let glow: Color
    let symbol: String

    static let all = [
        RoomChoice(id: 0, title: "雨夜窗边", image: thumbnail("Rain"),
                   sky: Color(red: 0.18, green: 0.38, blue: 0.59), shadow: Color(red: 0.10, green: 0.12, blue: 0.24),
                   glow: .cyan, symbol: "cloud.rain.fill"),
        RoomChoice(id: 1, title: "暖灯书房", image: thumbnail("Amber"),
                   sky: Color(red: 0.72, green: 0.37, blue: 0.12), shadow: Color(red: 0.26, green: 0.11, blue: 0.12),
                   glow: .yellow, symbol: "lamp.desk.fill"),
        RoomChoice(id: 2, title: "晨光庭院", image: thumbnail("Garden"),
                   sky: Color(red: 0.77, green: 0.83, blue: 0.54), shadow: Color(red: 0.055, green: 0.25, blue: 0.21),
                   glow: Color(red: 1, green: 0.99, blue: 0.79), symbol: "sun.max.fill")
    ]

    private static func thumbnail(_ name: String) -> NSImage? {
        let file = Bundle.main.url(forResource: name, withExtension: "png")
            ?? Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Rooms")
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 360
        ]
        guard let file,
              let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let photo = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }
        return NSImage(cgImage: photo, size: .zero)
    }
}

private struct RoomTile: View {
    let room: RoomChoice
    @Binding var selection: Int
    @State private var hovered = false
    private var selected: Bool { room.id == selection }

    var body: some View {
        let border = selected ? seaGlass : Color.white.opacity(hovered ? 0.6 : 0.17)
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        Button { selection = room.id } label: {
            GeometryReader { frame in
                ZStack {
                    if let photo = room.image {
                        Image(nsImage: photo).resizable().scaledToFill()
                            .frame(width: frame.size.width, height: frame.size.height)
                    } else {
                        LinearGradient(colors: [room.sky, room.shadow], startPoint: .topLeading, endPoint: .bottomTrailing)
                            .overlay(RadialGradient(colors: [room.glow.opacity(0.55), .clear],
                                                    center: UnitPoint(x: 0.22, y: 0.16), startRadius: 0, endRadius: 62))
                        Image(systemName: room.symbol).font(.system(size: 21, weight: .medium))
                            .foregroundStyle(.white.opacity(0.92)).offset(y: -9)
                    }
                    LinearGradient(stops: [.init(color: .clear, location: 0.37),
                                           .init(color: .black.opacity(0.82), location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                }
                .overlay(alignment: .bottom) {
                    Text(room.title).font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white).shadow(radius: 2).padding(.bottom, 8)
                }
                .overlay(alignment: .topTrailing) {
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .symbolRenderingMode(.palette).foregroundStyle(panelColor, seaGlass)
                            .shadow(color: .black.opacity(0.45), radius: 2).padding(6)
                    }
                }
                .clipShape(shape)
                .overlay(shape.strokeBorder(border, lineWidth: selected ? 2 : 1))
                .contentShape(shape)
            }.frame(height: 81)
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityLabel(room.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct SeabedGrid: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.043, green: 0.087, blue: 0.102),
                                    Color(red: 0.065, green: 0.18, blue: 0.19)],
                           startPoint: .top, endPoint: .bottom)
            Canvas { canvas, size in
                var grid = Path()
                for i in 0...12 {
                    let x = 17 + (size.width - 34) * CGFloat(i) / 12
                    grid.move(to: CGPoint(x: x, y: 0))
                    grid.addLine(to: CGPoint(x: x, y: size.height))
                }
                for i in 0...5 {
                    let y = 17 + (size.height - 34) * CGFloat(i) / 5
                    grid.move(to: CGPoint(x: 0, y: y))
                    grid.addLine(to: CGPoint(x: size.width, y: y))
                }
                canvas.stroke(grid, with: .color(seaGlass.opacity(0.09)), lineWidth: 0.7)
            }
            VStack {
                Text("远")
                Spacer()
                Label("近", systemImage: "video.fill")
            }
            .font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.48)).padding(.vertical, 3)
        }
        .accessibilityLabel("鱼缸俯视图，越靠下离镜头越近")
    }
}

// Small vector identification plates. Kept independent of the live Metal scene.
private struct FishIcon: View {
    let kind: Int

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 100, y: size.height / 80)
            Self.draw(kind, in: &context)
        }
        .accessibilityHidden(true)
    }

    private static func draw(_ k: Int, in ctx: inout GraphicsContext) {
        let ink = Color(red: 0.06, green: 0.08, blue: 0.13)
        let cream = Color(red: 1, green: 0.97, blue: 0.83)
        let yellow = Color(red: 1, green: 0.82, blue: 0.06)
        let royal = Color(red: 0.11, green: 0.37, blue: 1)
        let tangerine = Color(red: 1, green: 0.37, blue: 0.04)
        let teal = Color(red: 0.18, green: 0.77, blue: 0.76)
        let violet = Color(red: 0.32, green: 0.21, blue: 0.76)




        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        func poly(_ points: [CGPoint]) -> Path {
            var path = Path()
            path.addLines(points)
            path.closeSubpath()
            return path
        }
        func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: x-r, y: y-r, width: r*2, height: r*2))
        }
        func arc(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint) -> Path {
            var path = Path()
            path.move(to: a)
            path.addQuadCurve(to: c, control: b)
            return path
        }

        if k >= 8 {
            // Freshwater plates use a shorter torso for veil tails, and an elongated
            // silhouette for koi, danios and tetras.
            let t = k - 8
            let width: CGFloat = [76, 61, 77, 67, 71, 55, 57, 78][t]
            let h: CGFloat = [13, 19, 9.5, 21, 29, 10, 13, 10][t]
            let silver = Color(red: 0.74, green: 0.87, blue: 0.93)
            let scarlet = Color(red: 0.96, green: 0.17, blue: 0.09)
            let base = [cream, tangerine, teal, silver, scarlet, teal, royal, silver][t]
            let fin = [cream, tangerine, silver, silver, teal, scarlet, scarlet, silver][t]
            let middle = (width + 5) / 2
            let fork: CGFloat = [16, 27, 15, 17, 15, 24, 27, 13][t]
            if [9, 13, 14].contains(k) {
                var veil = Path()
                veil.move(to: at(width-10,42))
                veil.addCurve(to: at(94,42-fork), control1: at(71,38), control2: at(64,10))
                veil.addCurve(to: at(92,42+fork), control1: at(84,33), control2: at(103,55))
                veil.addQuadCurve(to: at(width-10,42), control: at(69,71))
                ctx.fill(veil, with: .linearGradient(Gradient(colors: [base, fin, k == 9 ? yellow : violet]),
                                                     startPoint: at(53,45), endPoint: at(102,53)))
                ctx.stroke(veil, with: .color(fin), lineWidth: 1.6)
                for i in -3...3 {
                    let y = CGFloat(i) * 6
                    ctx.stroke(arc(at(53,42), at(76,39+y*0.6), at(90,42+y)), with: .color(cream.opacity(0.36)), lineWidth: 1)
                    if k == 13 { ctx.fill(dot(80+abs(y)*0.4,42+y,2.1), with: .color(ink.opacity(0.8))) }
                }
                if k == 9 {
                    ctx.stroke(arc(at(56,44), at(71,62), at(91,70)), with: .color(cream.opacity(0.85)), lineWidth: 3)
                }
            } else if k == 12 {
                let fan = poly([at(60,42), at(88,28), at(94,43), at(88,54)])
                ctx.fill(fan, with: .color(teal.opacity(0.83)))
            } else {
                let caudal = poly([at(width-10,42), at(96,42-fork), at(87,42), at(96,42+fork)])
                ctx.fill(caudal, with: .color(fin.opacity(0.83)))
                ctx.stroke(caudal, with: .color(cream.opacity(0.6)), lineWidth: 1)
            }
            if k == 11 {
                for sign: CGFloat in [-1, 1] {
                    var finPath = Path()
                    finPath.move(to: at(19,42))
                    finPath.addQuadCurve(to: at(61,42+sign*39), control: at(24,42+sign*29))
                    finPath.addQuadCurve(to: at(69,42), control: at(49,42+sign*9))
                    ctx.fill(finPath, with: .color(silver))
                    ctx.stroke(arc(at(28,41), at(37,42+sign*17), at(56,42+sign*33)), with: .color(ink), lineWidth: 4)
                }
                for x: CGFloat in [22, 28] {
                    ctx.stroke(arc(at(x,52), at(x+2,68), at(x+13,79)), with: .color(cream), lineWidth: 1.4)
                }
            } else if k == 14 {
                ctx.stroke(arc(at(22,43), at(48,6), at(74,20)), with: .color(royal), lineWidth: 11)
                ctx.stroke(arc(at(24,48), at(45,74), at(80,60)), with: .color(scarlet), lineWidth: 14)
                ctx.stroke(arc(at(21,40), at(43,5), at(73,16)), with: .color(teal), lineWidth: 3)
            } else {
                let dorsal = poly([at(22,39), at(middle+1,36-h), at(width-2,42-h*0.69), at(width-5,42)])
                ctx.fill(dorsal, with: .color(fin.opacity(0.83)))
                ctx.fill(poly([at(21,47), at(middle+7,48+h), at(middle+13,45)]), with: .color(fin.opacity(0.76)))
            }
            var torso = Path()
            torso.move(to: at(5,44))
            torso.addCurve(to: at(middle,42-h), control1: at(12,39-h*0.25), control2: at(13,42-h))
            torso.addCurve(to: at(width,39), control1: at(width-6,42-h), control2: at(width-6,38))
            torso.addLine(to: at(width,45))
            torso.addCurve(to: at(middle,42+h), control1: at(width-6,45), control2: at(width-8,42+h))
            torso.addQuadCurve(to: at(5,44), control: at(12,42+h))
            var skin = ctx
            skin.clip(to: torso)
            let shades = Gradient(colors: [ink.opacity(0.65),base,base,cream])
            skin.fill(torso,with:.linearGradient(shades,startPoint:at(32,38-h),endPoint:at(32,44+h)))
            switch k {
            case 8:
                for (x,y,r) in [(22,34,8), (41,38,9), (55,32,10), (66,42,5)] {
                    skin.fill(dot(CGFloat(x),CGFloat(y),CGFloat(r)),with:.color(scarlet))
                }
                for (x,y,r) in [(33,43,5), (48,30,4), (58,44,5)] {
                    skin.fill(dot(CGFloat(x),CGFloat(y),CGFloat(r)),with:.color(ink))
                }
            case 9:
                skin.fill(dot(36,47,10), with:.color(yellow.opacity(0.54)))
                skin.fill(dot(22,33,9), with:.color(scarlet.opacity(0.7)))
            case 10:
                skin.stroke(arc(at(15,41),at(51,37),at(79,42)),with:.color(.cyan),lineWidth:6)
                skin.stroke(arc(at(33,47),at(62,50),at(79,44)),with:.color(.red),lineWidth:8)
                skin.stroke(arc(at(17,41),at(51,37),at(79,42)),with:.color(.white),lineWidth:1)
            case 11:
                for x: CGFloat in [15, 31, 49, 63] {
                    skin.stroke(arc(at(x+7,18),at(x-7,44),at(x+10,70)),with:.color(ink),lineWidth:5.5)
                }
            case 12:
                for j in 0...9 {
                    let x = CGFloat(j) * 5 + 22
                    var stripe = Path()
                    stripe.move(to: at(x,12))
                    stripe.addCurve(to: at(x,69), control1: at(x-18,26), control2: at(x+16,52))
                    skin.stroke(stripe,with:.color(teal),lineWidth:2.6)
                }
            case 13:
                for x: CGFloat in [24,34,44] {
                    skin.fill(dot(x,39,5), with:.color(tangerine))
                    skin.fill(dot(x+3,46,3), with:.color(ink))
                }
            case 14:
                for x: CGFloat in [25,31,37,43,49] {
                    skin.stroke(arc(at(x,31),at(x-3,41),at(x+5,49)),with:.color(.cyan),lineWidth:2)
                }
            default:
                for y: CGFloat in [35,40,45,50] {
                    skin.stroke(arc(at(15,y),at(46,y-2),at(82,y+1)),with:.color(ink),lineWidth:2.6)
                }
            }
            ctx.stroke(torso,with:.color(cream.opacity(0.47)),lineWidth:0.9)
            ctx.fill(poly([at(22,44), at(35,45), at(31,50)]),with:.color(ink.opacity(0.35)))
            ctx.fill(dot(15,40,4), with:.color(cream))
            ctx.fill(dot(15,40,2.9), with:.color(ink))
            ctx.fill(dot(14,39,1), with:.color(.white))
            return
        }

        let base = [tangerine, royal, yellow, royal, cream, teal, violet, cream][k]
        let deep = [Color.red, Color.indigo, Color.orange, royal, Color.gray, Color.blue, Color.indigo, Color.gray][k]
        let h: CGFloat = [16, 19, 24, 22, 24, 14, 21, 15][k]
        let tailColor = (k == 1 || k == 3) ? yellow : (k == 4 || k == 7) ? ink : base
        if k == 0 || k == 3 || k == 6 {
            var tail = Path()
            tail.move(to: at(63,42))
            tail.addCurve(to: at(91,28), control1: at(76,43), control2: at(84,27))
            tail.addQuadCurve(to: at(91,56), control: at(101,42))
            tail.addQuadCurve(to: at(63,42), control: at(83,53))
            ctx.fill(tail, with: .color(tailColor))
            ctx.stroke(tail, with: .color(k == 0 ? ink : cream.opacity(0.3)), lineWidth: 2)
        } else {
            let tip: CGFloat = k == 7 ? 26 : 17
            let fork: CGFloat = k == 7 || k == 5 ? 78 : 89
            let tail = poly([at(60,42), at(96,42-tip), at(fork,42), at(96,42+tip)])
            ctx.fill(tail, with: .color(tailColor))
            if k == 7 || k == 4 {
                ctx.stroke(tail, with: .color(cream), lineWidth: 1.2)
            }
        }
        if k == 7 {
            for sign: CGFloat in [1, -1] {
                let fin = poly([at(26,42), at(45,42+sign*29), at(48,42+sign*15),
                                at(79,42+sign*31), at(61,42+sign*12), at(72,42)])
                ctx.fill(fin, with: .color(ink))
                ctx.stroke(fin, with: .color(cream), lineWidth: 1.4)
                for x in stride(from: CGFloat(49), through: 67, by: 6) {
                    ctx.fill(dot(x, 42+sign*(x-14)*0.44, 1.6), with: .color(cream))
                }
            }
        } else if k == 4 {
            var banner = Path()
            banner.move(to: at(22,32))
            banner.addCurve(to: at(95,4), control1: at(45,-8), control2: at(54,17))
            banner.addQuadCurve(to: at(51,16), control: at(82,11))
            banner.addLine(to: at(68,35))
            banner.closeSubpath()
            ctx.fill(banner, with: .color(cream))
            ctx.fill(poly([at(27,56), at(55,76), at(69,54)]), with: .color(ink))
        } else {
            var dorsal = Path()
            dorsal.move(to: at(17,35))
            dorsal.addQuadCurve(to: at(65,42-h), control: at(38,35-1.6*h))
            dorsal.addLine(to: at(73,40))
            ctx.fill(dorsal, with: .color(base))
            ctx.stroke(dorsal, with: .color(k == 0 ? ink : cream.opacity(0.27)), lineWidth: 1.8)
            ctx.fill(poly([at(27,50), at(46,52+h*0.9), at(46,51)]), with: .color(base))
        }

        let snout: CGFloat = k == 2 || k == 4 ? 2 : 6
        var body = Path()
        body.move(to: at(snout,46))
        body.addCurve(to: at(42,42-h), control1: at(17,42-h*0.28), control2: at(14,42-h))
        body.addCurve(to: at(76,38), control1: at(67,42-h), control2: at(66,35))
        body.addLine(to: at(76,46))
        body.addCurve(to: at(39,42+h), control1: at(66,47), control2: at(63,42+h))
        body.addQuadCurve(to: at(snout,46), control: at(19,42+h))
        var coat = ctx
        coat.clip(to: body)
        coat.fill(body, with: .linearGradient(Gradient(colors: [deep, base, base, cream]),
                                             startPoint: at(37,39-h), endPoint: at(37,48+h)))
        switch k {
        case 0:
            for x: CGFloat in [24, 46, 68] {
                let stripe = arc(at(x+3,16), at(x-6,42), at(x+5,65))
                coat.stroke(stripe, with: .color(ink), lineWidth: x == 46 ? 16 : 11)
                coat.stroke(stripe, with: .color(.white), lineWidth: x == 46 ? 10 : 6)
            }
        case 1:
            coat.stroke(arc(at(12,36), at(54,11), at(76,47)), with: .color(ink), lineWidth: 8)
            coat.stroke(arc(at(38,52), at(49,41), at(71,40)), with: .color(ink), lineWidth: 7)
            coat.fill(dot(61,37,8), with: .color(ink))
        case 2:
            coat.stroke(arc(at(27,46), at(54,40), at(71,42)), with: .color(cream.opacity(0.66)), lineWidth: 2)
        case 3:
            for y in stride(from: CGFloat(21), through: 65, by: 6) {
                coat.stroke(arc(at(28,y+5), at(39,y-12), at(78,y)), with: .color(yellow), lineWidth: 2.7)
            }
            coat.stroke(arc(at(3,42), at(24,33), at(29,42)), with: .color(ink), lineWidth: 11)
        case 4:
            coat.stroke(arc(at(35,14), at(13,36), at(30,63)), with: .color(ink), lineWidth: 13)
            coat.stroke(arc(at(51,14), at(65,45), at(45,69)), with: .color(ink), lineWidth: 15)
            coat.stroke(arc(at(56,14), at(78,43), at(57,69)), with: .color(yellow), lineWidth: 8)
        case 5:
            coat.fill(dot(41,42,20), with: .color(.mint.opacity(0.29)))
        case 6:
            coat.fill(dot(44,42,18), with: .color(tangerine))
            for x in stride(from: CGFloat(26), through: 65, by: 5) {
                coat.stroke(arc(at(x+2,22), at(x-2,42), at(x+4,61)), with: .color(violet.opacity(0.86)), lineWidth: 2)
            }
        default:
            for x: CGFloat in [19, 38, 58] {
                coat.stroke(arc(at(x+3,17), at(x-4,42), at(x+7,66)), with: .color(ink), lineWidth: 9)
                for y: CGFloat in [31, 38, 45, 52] {
                    coat.fill(dot(x,y,1.35), with: .color(.white))
                }
            }
        }

        coat.stroke(arc(at(23,39), at(31,45), at(23,52)), with: .color(ink.opacity(0.35)), lineWidth: 1.3)
        coat.fill(poly([at(28,44), at(46,39), at(42,52)]), with: .color(ink.opacity(0.24)))
        coat.stroke(arc(at(28,44), at(36,43), at(45,41)), with: .color(cream.opacity(0.72)), lineWidth: 1.3)
        ctx.stroke(body, with: .color(cream.opacity(0.25)), lineWidth: 0.9)
        ctx.fill(dot(17,39,4.2), with: .color(cream))
        ctx.fill(dot(17,39,3.1), with: .color(ink))
        ctx.fill(dot(16,37.7,1.1), with: .color(.white))
    }
}
