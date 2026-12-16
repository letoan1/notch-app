import AppKit
import SwiftUI
import Combine
import Carbon.HIToolbox

/// Cửa sổ trong suốt phủ vùng notch, nằm trên menu bar.
final class NotchPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(contentRect: contentRect,
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        isFloatingPanel = true
        hidesOnDeactivate = false
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        applySharing()
    }

    func applySharing() { sharingType = SettingsStore.shared.hideInScreenShare ? .none : .readOnly }

    /// Chỉ nhận bàn phím khi đang có câu hỏi của Claude (ô "Khác…"); còn lại click không lấy focus
    /// khỏi app đang dùng.
    var allowsKey = false
    /// Tab Ngân hàng đang mở: bấm vào ô số tiền thì nhận bàn phím (không tự giành focus).
    var allowsBankKey = false
    override var canBecomeKey: Bool { allowsKey || allowsBankKey }
    override var canBecomeMain: Bool { false }
    // Không để AppKit đẩy cửa sổ xuống dưới menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }
}

/// Notch trên 1 màn hình: panel + model riêng (mở/thu, kích thước notch), dữ liệu dùng chung.
@MainActor
final class NotchSlot {
    let panel = NotchPanel(contentRect: NSRect(origin: .zero, size: NotchController.canvas))
    let model = NotchModel()
    var screen: NSScreen
    var peekToken = 0

    private var bankSink: AnyCancellable?

    init(screen: NSScreen) {
        self.screen = screen
        panel.ignoresMouseEvents = true
        let panel = self.panel
        bankSink = VietQRStore.shared.$panelOpen.combineLatest(model.$expanded).sink { open, expanded in
            panel.allowsBankKey = expanded && open
        }
    }

    func place() {
        model.update(for: screen)
        let f = screen.frame
        panel.setFrame(NSRect(x: f.midX - NotchController.canvas.width / 2,
                              y: f.maxY - NotchController.canvas.height,
                              width: NotchController.canvas.width,
                              height: NotchController.canvas.height),
                       display: true)
        panel.orderFrontRegardless()
    }
}

@MainActor
final class NotchController {
    // Đủ rộng cho notch mở cỡ Rộng (620 × 1,15) cộng hai cột nút tròn hai bên.
    /// Cao đủ cho thẻ câu hỏi 2 hàng lựa chọn ở cỡ Rộng (32 + 252 × 1,15 ≈ 322).
    static let canvas = CGSize(width: 840, height: 340)

    /// Thẻ câu hỏi: 1 hàng lựa chọn (≤ 2) vừa 222pt; 2 hàng có mô tả 2 dòng cần ~240pt nên cho 252pt.
    /// Pixel xếp lựa chọn thành dòng chữ gọn nên luôn vừa 222pt.
    static func questionBodyHeight(_ questions: [AskQuestion]) -> CGFloat {
        if Theme.isPixel { return NotchModel.tallBodyHeight }
        // Ô lựa chọn rộng ~270pt: mô tả quá ~45 ký tự (cỡ 10) hoặc câu hỏi quá ~70 ký tự sẽ xuống dòng.
        let crowded = questions.contains { q in
            (q.options.count + 1) / 2 >= 2 && (q.text.count > 70 || q.options.contains { $0.description.count > 45 })
        }
        return crowded ? 252 : NotchModel.tallBodyHeight
    }

    let media = NowPlaying()
    let permissions = PermissionCenter()
    let tray = TrayStore()
    let calendar = CalendarStore()
    let camera = CameraMirror()
    /// Mỗi màn hình hiện notch có 1 slot; chế độ "Tất cả màn hình" thì nhiều slot cùng lúc.
    private var slots: [NotchSlot] = []
    /// Slot dưới chuột / đang mở. Chỉ slot này được mở, các slot khác giữ thu gọn.
    private var active: NotchSlot!
    private var model: NotchModel { active.model }
    private var panel: NotchPanel { active.panel }
    private var screen: NSScreen { active.screen }
    private var hoverTimer: Timer?
    private var lastInside = Date.distantPast
    /// Vùng notch (toạ độ màn hình) ở lần tick gần nhất: biết chuột còn trên notch không.
    private var lastHot = NSRect.zero
    /// App đang dùng gần nhất (không phải Roost): trả bàn phím về đây khi Roost tự thành app đang dùng (sau hộp chọn file).
    private var keyReturnPending = false
    /// showInNotch đang mở lại màn TeamLink (đang cất): bỏ qua lần panelOpen=false khi dọn màn cũ.
    private var teamReopening = false
    // Theo dõi kéo file toàn hệ thống: cửa sổ đang ignoresMouseEvents nên không tự nhận drag.
    private var wasLeftDown = false
    private var dragCountAtMouseDown = 0
    private var fileDragActive = false

    private let settings = SettingsStore.shared
    private let hotKey = HotKey()
    /// Phím tắt gọi Rái (trợ lý), id riêng để không lẫn với phím mở notch.
    private let raiHotKey = HotKey(id: 2)
    /// Phím tắt tra nhanh của Rái (id 3, 4 đã dùng cho thẻ xin quyền).
    private let lookupHotKey = HotKey(id: 5)
    private let projectHotKey = HotKey(id: 6)
    private let projectLaunchKeys: [(destination: ProjectWorkspaces.Destination, key: HotKey, code: UInt32)] = [
        (.editor, HotKey(id: 7), UInt32(kVK_ANSI_1)),
        (.terminal, HotKey(id: 8), UInt32(kVK_ANSI_2)),
        (.link, HotKey(id: 9), UInt32(kVK_ANSI_3)),
        (.task, HotKey(id: 10), UInt32(kVK_ANSI_4)),
    ]
    private var projectLaunchKeysRegistered = false
    private var cancellables = Set<AnyCancellable>()
    /// Menu chuột phải đang mở: giữ notch, không thu lại (thu lại sẽ đóng menu).
    private var menuTracking = false
    /// Mở bằng phím tắt: giữ mở tới khi bấm lại phím tắt hoặc chuột vào rồi rời notch.
    private var pinned = false
    /// Tăng mỗi lần notch đổi mở ↔ đóng: hẹn giờ gắn với một lần mở / đóng thấy khác thì bỏ.
    private var expandGeneration = 0
    private var hoverStart: Date?
    private var mouseMonitors: [Any] = []

    init() {
        Theme.registerFonts()
        layout()

        // @Published phát trước khi gán → receive(on:) để đọc giá trị mới.
        settings.$language.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuildRootView() }
        }.store(in: &cancellables)
        settings.$theme.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuildRootView() }
        }.store(in: &cancellables)
        settings.$racingNumber.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in
            MainActor.assumeIsolated {
                if Theme.isF1 { self?.rebuildRootView() }
            }
        }.store(in: &cancellables)
        settings.$hotkey.receive(on: DispatchQueue.main).sink { [weak self] _ in
            MainActor.assumeIsolated { self?.applyHotkey() }
        }.store(in: &cancellables)
        settings.$displayMode.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in
            MainActor.assumeIsolated { self?.layout() }
        }.store(in: &cancellables)
        settings.$noNotchStyle.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in
            MainActor.assumeIsolated { self?.layout() }
        }.store(in: &cancellables)
        // Chuột theo sự kiện (không cần quyền Accessibility): notch thu gọn + chuột đứng yên = không thức dậy.
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseDown, .leftMouseUp, .rightMouseDown]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] event in
            let type = event.type
            MainActor.assumeIsolated { self?.mouseEvent(type) }
        }) { mouseMonitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            let type = event.type
            MainActor.assumeIsolated { self?.mouseEvent(type) }
            return event
        }) { mouseMonitors.append(local) }
        // Chọn file trong khay → panel nhận bàn phím (Space = Xem nhanh), bỏ chọn → trả lại.
        tray.$selection.receive(on: DispatchQueue.main).sink { [weak self] _ in
            MainActor.assumeIsolated { self?.updateKeyFocus() }
        }.store(in: &cancellables)

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated {
                guard let self else { return event }
                return self.handleKey(event)
            }
        }
        // Yêu cầu của Claude tới lúc chuột đứng yên vẫn phải mở notch.
        permissions.$requests.receive(on: DispatchQueue.main).sink { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }.store(in: &cancellables)
        // Mở / đóng màn chi tiết của thẻ Claude: đổi chiều cao notch và quyền nhận bàn phím.
        permissions.$detailID.receive(on: DispatchQueue.main).sink { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }.store(in: &cancellables)
        // Mở / đóng từ script (kiểm thử, phím tắt bên ngoài): DistributedNotificationCenter, không phải notifyutil.
        // osascript -l JavaScript -e 'ObjC.import("Foundation"); $.NSDistributedNotificationCenter.defaultCenter
        //   .postNotificationNameObjectUserInfoDeliverImmediately("io.github.letoan1.roost.toggle", $(), $(), true)'
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("io.github.letoan1.roost.toggle"),
                                                            object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.toggleFromHotkey() }
        }
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("io.github.letoan1.roost.onboarding"),
                                                            object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { OnboardingWindowController.shared.show() }
        }
        // Xem lại lời chào (nút "Xem thử" trong Cài đặt, hoặc script đo độ mượt).
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("io.github.letoan1.roost.welcome"),
                                                            object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.showWelcome() }
        }
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("io.github.letoan1.roost.settings"),
                                                            object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { SettingsWindowController.shared.show() }
        }
        hotKey.onPress = { [weak self] in
            MainActor.assumeIsolated { self?.toggleFromHotkey() }
        }
        setUpRai()
        setUpTeam()
        setUpProjects()
        for (name, tracking) in [(NSMenu.didBeginTrackingNotification, true),
                                 (NSMenu.didEndTrackingNotification, false)] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.menuTracking = tracking }
            }
        }

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.layout() }
        }

        // Poll vị trí chuột thay vì global event monitor: không cần quyền Accessibility.
        scheduleHover(Self.fastPoll)
        // Vuốt trackpad / lăn chuột trên vùng lịch → chuyển tuần.
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            MainActor.assumeIsolated { self?.handleScroll(event) ?? event }
        }
        media.start()
        LyricsStore.shared.bind(media)
        SleepTimer.shared.bind(media)
        permissions.start()
        battery.onPlugIn = { [weak self] status in
            MainActor.assumeIsolated {
                if RaceEngineer.on && AlertSettings.shared.battery && status.charging {
                    RaceEngineer.shared.send(.charging, title: "ERS  \(status.percent)%", id: "ers")
                } else {
                    self?.showPeek(.charge(.init(percent: status.percent, charging: status.charging)))
                }
            }
        }
        battery.start()
        audio.onHeadphonesChange = { on in
            MainActor.assumeIsolated {
                PetState.shared.wearingHeadphones = on
                BluetoothAudio.shared.refresh()
            }
        }
        audio.onConnect = { [weak self] device in
            MainActor.assumeIsolated {
                if self?.settings.showPet == true { PetState.shared.react(.headphones) }
                BluetoothBattery.level(named: device.name) { level in
                    DispatchQueue.main.async {
                        AlertCenter.shared.post(NotchAlert(
                            kind: .device, title: device.name, highlight: nil, subtitle: L("Đã kết nối", "Connected"),
                            icon: .symbol(device.symbol), tone: .neutral, priority: 0, duration: 3.5, action: .none,
                            ring: level))
                    }
                }
            }
        }
        audio.start()
        SystemMonitor.shared.start(battery: battery)
        SystemMonitor.shared.$fullscreenDisplays.receive(on: DispatchQueue.main).sink { [weak self] _ in
            MainActor.assumeIsolated { self?.applyMinimal() }
        }.store(in: &cancellables)
        SystemMonitor.shared.$lowPower.receive(on: DispatchQueue.main).sink { [weak self] low in
            MainActor.assumeIsolated {
                AudioSpectrum.suppressed = low
                self?.media.syncSpectrum()
            }
        }.store(in: &cancellables)
        media.$track.receive(on: DispatchQueue.main).sink { [weak self] track in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.updatePetMood(force: true)
                // Đổi bài khi đang phát → nhảy mừng.
                let title = track?.title
                if let title, title != self.lastTitle, self.lastTitle != nil, track?.isPlaying == true, self.settings.showPet {
                    PetState.shared.react(.happy)
                }
                self.lastTitle = title
            }
        }.store(in: &cancellables)
        tray.$files.receive(on: DispatchQueue.main).sink { [weak self] files in
            MainActor.assumeIsolated {
                guard let self else { return }
                if files.count > self.lastTrayCount, self.settings.showPet { PetState.shared.react(.happy) }
                self.lastTrayCount = files.count
            }
        }.store(in: &cancellables)
        // Thả file lên notch: bay vào khay rồi mới thêm (ô mới nảy ra, badge nảy, notch "nuốt").
        tray.onDrop = { [weak self] urls, point in
            MainActor.assumeIsolated { self?.flyIntoTray(urls, from: point) }
        }
        PetState.shared.startIdleActions()
        // Kiểm tra "rảnh lâu → ngủ" thưa: 30s/lần.
        petTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updatePetMood(force: true) }
        }
        petTimer?.tolerance = 5
        screenshots.onNew = { [weak self] url, thumb in
            MainActor.assumeIsolated {
                guard let self, self.settings.screenshotsToTray, self.settings.showTray else { return }
                self.tray.add(url)
                self.showPeek(.screenshot(thumb))
            }
        }
        screenshots.keep = { [weak self] in
            MainActor.assumeIsolated { self?.tray.retainedURLs ?? [] }
        }
        settings.$screenshotsToTray.combineLatest(settings.$showTray).receive(on: DispatchQueue.main).sink { [weak self] on, tray in
            MainActor.assumeIsolated { self?.screenshots.setEnabled(on && tray) }
        }.store(in: &cancellables)
        // Mở khoá bằng khuôn mặt: lời chào sau khi mở khoá (mọi cách). Debug notification không tới được đây.
        FaceUnlockController.shared.onUnlock = { [weak self] name in
            MainActor.assumeIsolated { self?.showPeek(.unlocked(name)) }
        }
        FaceUnlockController.shared.start()
        // Claude: phiên chờ bạn / hạn mức đặt lại → thông báo nhanh; nhạc trên màn hình khoá.
        permissions.onNotice = { [weak self] notice in self?.showPeek(.claude(notice)) }
        ClaudeUsage.shared.onReset = { [weak self] w in
            if RaceEngineer.on {
                RaceEngineer.shared.send(.quota("Claude " + w.short.uppercased(), percent: nil), title: "GREEN FLAG", id: "claude." + w.short)
            } else { self?.showPeek(.claude(.reset(w))) }
        }
        RaceEngineer.shared.listen(calendar: calendar)
        // Rái chủ động nhắc (tóm tắt đầu ngày, sắp họp mà Claude Code còn chờ, mức dùng sắp chạm trần).
        AlertCenter.shared.openNotch = { [weak self] in
            guard let self, !self.model.expanded else { return }
            self.activateSlotUnderMouse()
            self.pinned = true
            self.setExpanded(true)
        }
        RaiNudges.shared.start(calendar: calendar, permissions: permissions)
        LockScreenMusic.shared.start(media: media, calendar: calendar)
        SoundCenter.shared.start()
        startSystemAlerts()
        settings.$realVisualizer.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in
            MainActor.assumeIsolated { self?.media.syncSpectrum() }
        }.store(in: &cancellables)
    }

    private func makeRootView(_ model: NotchModel) -> NSView {
        FirstMouseHostingView(rootView: NotchRootView(model: model, media: media, permissions: permissions,
                                                      tray: tray, calendar: calendar, camera: camera,
                                                      settings: settings))
    }

    /// Đổi ngôn ngữ: dựng lại toàn bộ view để mọi chuỗi L(...) được tính lại.
    private func rebuildRootView() {
        for slot in slots { slot.panel.contentView = makeRootView(slot.model) }
    }

    private func applyHotkey() {
        if let (code, mods) = settings.hotkey.carbon {
            hotKey.register(keyCode: code, modifiers: mods)
        } else {
            hotKey.unregister()
        }
    }

    // MARK: - Rái

    private func setUpRai() {
        let rai = RaiAssistant.shared
        raiHotKey.onPress = { [weak self] in
            MainActor.assumeIsolated { self?.raiFromHotkey() }
        }
        rai.$hotkey.receive(on: DispatchQueue.main).sink { [weak self] key in
            MainActor.assumeIsolated {
                if let (code, mods) = key.carbon { self?.raiHotKey.register(keyCode: code, modifiers: mods) }
                else { self?.raiHotKey.unregister() }
            }
        }.store(in: &cancellables)
        lookupHotKey.onPress = {
            Task { @MainActor in await RaiLookup.shared.trigger() }
        }
        RaiLookup.shared.$hotkey.receive(on: DispatchQueue.main).sink { [weak self] key in
            MainActor.assumeIsolated {
                if let (code, mods) = key.carbon { self?.lookupHotKey.register(keyCode: code, modifiers: mods) }
                else { self?.lookupHotKey.unregister() }
            }
        }.store(in: &cancellables)
        // Mở: panel nhận bàn phím ngay (ô hỏi có focus). Đóng: trả bàn phím, mở bằng phím tắt thì thu notch.
        rai.$panelOpen.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.active != nil else { return }
                if RaiAssistant.shared.panelOpen {
                    ProjectWorkspaces.shared.close()
                    TeamLink.shared.close()
                    self.updateKeyFocus()
                    if self.model.expanded { self.panel.makeKey() }
                } else if self.model.expanded, self.pinned, !ProjectWorkspaces.shared.panelOpen {
                    self.setExpanded(false)
                }
                self.tick()
            }
        }.store(in: &cancellables)
        rai.collapseNotch = { [weak self] in
            guard let self, self.active != nil, self.model.expanded else { return }
            self.setExpanded(false)
        }
        // Bấm thẻ "Rái trả lời xong": mở notch về đúng cuộc trò chuyện.
        rai.showInNotch = { [weak self] in
            guard let self else { return }
            if !self.model.expanded {
                self.activateSlotUnderMouse()
                self.pinned = true
                self.setExpanded(true)
            }
            RaiAssistant.shared.present()
            self.updateKeyFocus()
            self.panel.makeKey()
            self.scheduleHover(Self.fastPoll)
        }
        // Bấm sang app khác (panel mất key) thì đóng Rái; notch thu theo chuột như thường.
        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: nil,
                                               queue: .main) { note in
            MainActor.assumeIsolated {
                guard note.object is NotchPanel, RaiAssistant.shared.panelOpen else { return }
                RaiAssistant.shared.close()
            }
        }
    }

    // MARK: - TeamLink

    private func setUpTeam() {
        let team = TeamLink.shared
        team.calendar = calendar
        calendar.objectWillChange.merge(with: FocusTimer.shared.objectWillChange)
            .receive(on: DispatchQueue.main).sink { team.publishActivity() }.store(in: &cancellables)
        // Mở: ô gửi nhận bàn phím ngay. Đóng: trả bàn phím như Rái.
        team.$panelOpen.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.active != nil else { return }
                if TeamLink.shared.panelOpen {
                    ProjectWorkspaces.shared.close()
                    self.updateKeyFocus()
                    if self.model.expanded { self.panel.makeKey() }
                } else if self.model.expanded, self.pinned, !self.teamReopening, !ProjectWorkspaces.shared.panelOpen {
                    // Mở bằng thẻ (notch đang ghim): đóng màn TeamLink thì thu notch, giống Rái.
                    // Đang mở lại từ trạng thái cất thì không: lần tắt đó chỉ là dọn màn cũ.
                    self.setExpanded(false)
                }
                self.tick()
            }
        }.store(in: &cancellables)
        // Bấm thẻ tin: mở notch về màn TeamLink. Notch thu gọn cho click xuyên xuống app bên dưới, app đó
        // giành bàn phím ngay sau cú bấm; đợi nó xong rồi mới mở màn TeamLink, không thì màn này tự đóng.
        team.showInNotch = { [weak self] in
            guard let self else { return }
            self.teamReopening = true
            if !self.model.expanded {
                self.activateSlotUnderMouse()
                self.pinned = true
                self.setExpanded(true)
            }
            let generation = self.expandGeneration
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.teamReopening = false
                    // Notch đã đóng (dù mở lại) trong lúc chờ: đừng bật TeamLink lên lần mở khác.
                    guard self.expandGeneration == generation, self.model.expanded else { return }
                    TeamLink.shared.present()
                    self.updateKeyFocus()
                    self.panel.makeKey()
                    self.scheduleHover(Self.fastPoll)
                }
            }
        }
        // Esc / bấm ra ngoài: notch đang ghim thì thu notch trước, màn TeamLink tắt sau khi thu xong
        // (tắt trước thì nội dung tab hiện lên giữa lúc thu, nhìn giật).
        team.dismissInNotch = { [weak self] in
            // Đang cất (notch đã thu): để yên, tắt lúc notch mở lại.
            guard let self, self.model.expanded, !TeamLink.shared.parked else { return }
            let away = !self.lastHot.contains(NSEvent.mouseLocation)
            if self.model.expanded, self.pinned || away { self.setExpanded(false) } else { TeamLink.shared.close() }
        }
        team.syncLayout = { [weak self] in self?.tick() }
        team.collapseNotch = { [weak self] in
            guard let self, self.model.expanded else { return }
            self.setExpanded(false)
        }
        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: nil,
                                               queue: .main) { note in
            MainActor.assumeIsolated {
                guard note.object is NotchPanel, TeamLink.shared.panelOpen, !TeamLink.shared.pickingFile else { return }
                TeamLink.shared.dismiss()
            }
        }
        // Sau hộp chọn file, Roost là app đang dùng: bấm sang app khác cũng đóng màn TeamLink.
        NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil,
                                               queue: .main) { _ in
            MainActor.assumeIsolated {
                guard TeamLink.shared.panelOpen, !TeamLink.shared.pickingFile else { return }
                TeamLink.shared.dismiss()
            }
        }
    }

    /// Phím tắt Rái: đọc đoạn đang chọn trước (khi app kia còn giữ bàn phím), rồi mở notch.
    private func raiFromHotkey() {
        let rai = RaiAssistant.shared
        if model.expanded, rai.panelOpen {
            rai.close()
            if model.expanded { setExpanded(false) }
            return
        }
        Task { @MainActor [weak self] in
            let grab = await SelectionGrabber.grab()
            guard let self else { return }
            if !self.model.expanded {
                self.activateSlotUnderMouse()
                self.pinned = true
                self.setExpanded(true)
            }
            rai.open(selection: grab.text, app: grab.app, pid: grab.pid)
            self.updateKeyFocus()
            self.panel.makeKey()
            self.scheduleHover(Self.fastPoll)
        }
    }

    private func toggleFromHotkey() {
        if !model.expanded { activateSlotUnderMouse() }
        if model.expanded {
            setExpanded(false)
        } else {
            pinned = true
            setExpanded(true)
        }
    }

    private func setUpProjects() {
        let projects = ProjectWorkspaces.shared
        projects.toggleInNotch = { [weak self] in
            if ProjectWorkspaces.shared.panelOpen {
                self?.setExpanded(false)
            } else {
                self?.showProjects()
            }
        }
        projects.showInNotch = { [weak self] in self?.showProjects() }
        projects.dismissInNotch = { [weak self] in
            if ProjectWorkspaces.shared.panelOpen { self?.setExpanded(false) }
        }
        projectHotKey.onPress = {
            MainActor.assumeIsolated { ProjectWorkspaces.shared.toggleInNotch?() }
        }
        projectHotKey.register(keyCode: UInt32(kVK_ANSI_P), modifiers: UInt32(controlKey | optionKey))
        for (destination, key, _) in projectLaunchKeys {
            key.onPress = { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, self.projectsWantKey, self.panel.isKeyWindow,
                          ProjectWorkspaces.shared.draft == nil else { return }
                    ProjectWorkspaces.shared.open(destination)
                }
            }
        }

        projects.$panelOpen.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }.store(in: &cancellables)
        projects.$draft.map { $0 != nil }.removeDuplicates().dropFirst()
            .receive(on: DispatchQueue.main).sink { [weak self] _ in
                MainActor.assumeIsolated { self?.syncProjectLaunchKeys() }
            }.store(in: &cancellables)
        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: nil,
                                               queue: .main) { [weak self] note in
            MainActor.assumeIsolated {
                guard let self, note.object as? NSWindow === self.panel, self.projectsWantKey else { return }
                self.setExpanded(false)
            }
        }
    }

    private func showProjects() {
        guard permissions.current == nil, !model.welcome, !model.welcomePending else { return }
        if !model.expanded {
            if settings.displayMode == .mouse { layout() }
            activateSlotUnderMouse()
            setExpanded(true)
        }
        ProjectWorkspaces.shared.present()
        RaiAssistant.shared.close()
        TeamLink.shared.close(animated: false, sync: false)
        VietQRStore.shared.panelOpen = false
        ChirpClient.shared.panelOpen = false
        LiveActivityCenter.shared.panelOpen = false
        tick()
        panel.makeKey()
    }

    private static var primaryScreen: NSScreen { NSScreen.screens.first ?? NSScreen.main! }

    private static func screen(containing point: NSPoint) -> NSScreen? {
        NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) }
    }

    /// Màn hình hiện notch theo cài đặt; màn hình không có notch thật thì vẽ notch giả.
    private func targetScreen() -> NSScreen {
        switch settings.displayMode {
        case .notch:
            return NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? Self.primaryScreen
        case .main, .all:
            return Self.primaryScreen
        case .mouse:
            return Self.screen(containing: NSEvent.mouseLocation) ?? Self.primaryScreen
        }
    }

    /// Dựng slot theo cài đặt: 1 notch, hoặc mỗi màn hình 1 notch. Giữ lại panel cũ khi được.
    private func layout() {
        lastHot = .zero  // vùng cũ có thể ở màn hình khác: tick sau tính lại
        let all = settings.displayMode == .all
        let screens = all ? NSScreen.screens : [targetScreen()]
        var pool = slots
        var kept: [NotchSlot] = []
        for target in screens {
            let slot: NotchSlot
            if let i = pool.firstIndex(where: { $0.screen.displayID == target.displayID }) {
                slot = pool.remove(at: i)
            } else if !all, !pool.isEmpty {
                slot = pool.removeFirst()   // chế độ 1 notch: dời panel sang màn hình mới
            } else {
                slot = NotchSlot(screen: target)
                slot.panel.contentView = makeRootView(slot.model)
            }
            slot.screen = target
            slot.place()
            kept.append(slot)
        }
        for slot in pool { slot.panel.orderOut(nil) }
        defer { applyMinimal() }
        let previous = active
        slots = kept
        if previous == nil || !kept.contains(where: { $0 === previous }) {
            active = slot(under: NSEvent.mouseLocation) ?? kept[0]
            if let previous { active.model.tab = previous.model.tab }
        }
    }

    private func slot(under point: NSPoint) -> NotchSlot? {
        guard let id = Self.screen(containing: point)?.displayID else { return nil }
        return slots.first { $0.screen.displayID == id }
    }

    /// Chuột sang màn hình khác (notch đang thu): chuyển quyền tương tác sang notch màn đó.
    private func activateSlotUnderMouse() {
        guard slots.count > 1, !model.expanded,
              let next = slot(under: NSEvent.mouseLocation), next !== active else { return }
        next.model.tab = model.tab
        hoverStart = nil
        active = next
    }

    // MARK: - Sự kiện chuột

    /// Lần tick gần nhất (systemUptime): chuột 120 Hz không cần tick theo từng sự kiện.
    private var lastTickAt: TimeInterval = 0
    private var tickQueued = false
    /// Giữ chuột / kéo file / đang chờ độ trễ hover: 60 Hz cho đúng lúc. Còn lại (notch mở, chuột sát notch) 30 Hz,
    /// bằng nhịp poll khi mở; trễ thêm tối đa ~17 ms, không thấy được bên cạnh closeGrace 80 ms.
    private var tickSpacing: TimeInterval {
        wasLeftDown || fileDragActive || hoverStart != nil ? 1.0 / 60 : 1.0 / 30
    }
    /// Chuột cách vùng notch xa hơn chừng này thì notch thu gọn không cần biết (đủ rộng cho cánh nở ra khi có nhạc).
    private static let nearMargin: CGFloat = 160

    /// Mọi sự kiện chuột đi qua đây. Notch thu gọn, không thẻ, chuột còn xa: chỉ cập nhật mắt thú cưng,
    /// bỏ qua `tick()` (trước đây mỗi sự kiện chạy cả tick, ~6% CPU khi rê chuột).
    private func mouseEvent(_ type: NSEvent.EventType) {
        // Bấm / thả chuột: tick ngay, không gộp (không được lỡ lần bấm).
        guard type == .mouseMoved || type == .leftMouseDragged else { return tick() }
        guard type == .mouseMoved, quietWhenFar else { return requestTick() }
        let mouse = NSEvent.mouseLocation
        let near = lastHot.isEmpty || lastHot.insetBy(dx: -Self.nearMargin, dy: -Self.nearMargin).contains(mouse)
        // Ra khỏi màn hình của notch: để tick chuyển slot / dời notch ("Theo con trỏ").
        guard !near, screen.frame.contains(mouse) else { return requestTick() }
        capsLock.check()  // dự phòng khi không có quyền Trợ năng (monitor flagsChanged không chạy)
        updatePetLook(mouse)
        if PetState.shared.mood == .sleep { updatePetMood(force: true) }  // chuột động là thức dậy ngay
    }

    /// Notch đang ở trạng thái mà tick không có gì để làm khi chuột ở xa (khớp với các nhánh trong `tick()`).
    private var quietWhenFar: Bool {
        !model.expanded && model.alert == nil && !model.welcome && !model.welcomePending
            && permissions.current == nil && !permissions.detailOpen
            && hoverStart == nil && !wasLeftDown && !fileDragActive && !panel.isKeyWindow
            && !menuTracking && !RoostMenu.shared.isNotchMenuOpen && !TrayQuickLook.shared.isActive
            && !TeamLink.shared.panelOpen
    }

    /// Gộp tick theo `tickSpacing`; lần dồn lại chạy ở cuối khoảng.
    private func requestTick() {
        guard !tickQueued else { return }
        let wait = lastTickAt + tickSpacing - ProcessInfo.processInfo.systemUptime
        guard wait > 0 else { return tick() }
        tickQueued = true
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.tickQueued = false
                self.tick()
            }
        }
    }

    private func tick() {
        lastTickAt = ProcessInfo.processInfo.systemUptime
        capsLock.check()
        // Lời chào đang hiện: không mở / đóng notch theo chuột, không timer (nút trên thẻ tự nhận click).
        if model.welcome || model.welcomePending { scheduleHover(nil); return }
        activateSlotUnderMouse()
        let mouse = NSEvent.mouseLocation
        // Cánh tính tối đa một lần mỗi tick, dùng chung cho thú cưng và vùng bắt.
        var wing: WingLayout? = settings.showPet && !model.card ? wingLayout() : nil
        updatePetLook(mouse, wing: wing ?? .none)  // notch mở thì vị trí thú cưng không phụ thuộc cánh
        updatePetMood()
        let questions = permissions.current?.questions ?? []
        let isQuestion = !questions.isEmpty
        // Rái cần chỗ cho câu trả lời: notch cao như thẻ câu hỏi. Màn chi tiết của thẻ Claude cũng vậy.
        // TeamLink: giữ chiều cao tới khi màn này tắt hẳn (sau khi notch thu xong), không hạ giữa lúc đang thu.
        let auxiliaryOpen = (model.expanded && (RaiAssistant.shared.panelOpen || ProjectWorkspaces.shared.panelOpen)
                             || TeamLink.shared.panelOpen) && permissions.current == nil
        let detail = permissions.detailOpen && !isQuestion
        // Béret: chữ viết tay cao hơn, thẻ xin quyền có thể không vừa thân thường (đẩy hàng tab lên mất):
        // nâng thân notch đúng bằng chiều cao đo được của thẻ.
        let cardHeight = model.permissionCardHeight.rounded(.up)
        let roomyCard = Theme.isBeret && permissions.current != nil && !isQuestion && !detail
            && cardHeight > NotchModel.normalBodyHeight
        let wantTall = isQuestion || auxiliaryOpen || detail || roomyCard
        if model.tall != wantTall { model.tall = wantTall }
        let questionHeight = isQuestion ? Self.questionBodyHeight(questions) : detail ? 252
            : roomyCard ? min(cardHeight, 252) : NotchModel.tallBodyHeight
        if model.tall, model.tallHeight != questionHeight { model.tallHeight = questionHeight }
        let wantMirror = model.tab == .mirror
        if model.mirrorMode != wantMirror { model.mirrorMode = wantMirror }
        updateKeyFocus()
        // Có yêu cầu quyền đang chờ: giữ notch mở cho tới khi bấm hoặc hook hết giờ.
        if permissions.current != nil {
            lastInside = Date()
            if !model.expanded { setExpanded(true) }
            scheduleHover(Self.slowPoll)
            return
        }
        // Menu chuột phải hoặc Quick Look đang mở: giữ notch mở (chuột rời notch để xem Quick Look là bình thường).
        // Rái đang mở: giữ notch tới khi Esc, bấm phím tắt lại hoặc bấm sang app khác.
        if (RaiAssistant.shared.panelOpen || TeamLink.shared.panelOpen) && model.expanded {
            lastInside = Date()
            scheduleHover(nil)
            return
        }
        if menuTracking || RoostMenu.shared.isNotchMenuOpen || TrayQuickLook.shared.isActive {
            lastInside = Date()
            TrayQuickLook.shared.checkClosed()
            return
        }
        // Tab đang chọn bị tắt trong Cài đặt → chuyển sang tab bật đầu tiên.
        let tabs = settings.enabledTabs
        if let first = tabs.first, !tabs.contains(model.tab) { model.tab = first }

        let wasDown = wasLeftDown
        let leftDown = updateDragState()
        let pressBegan = leftDown && !wasDown
        recordPointer(mouse)
        // "Theo con trỏ": notch nhảy sang màn hình có chuột (chỉ khi đang thu gọn).
        if settings.displayMode == .mouse, !model.expanded,
           let under = Self.screen(containing: mouse), under.displayID != screen.displayID {
            layout()
            wing = nil  // slot đang hoạt động có thể đã đổi
        }
        let wl: WingLayout = model.card ? .none : (wing ?? wingLayout())
        let size = model.shapeSize(wings: wl)
        let f = screen.frame
        // Đang kéo file thì nới vùng bắt rộng hơn cho dễ "ném" vào notch.
        let margin: (CGFloat, CGFloat) = fileDragActive && !model.expanded ? (40, 30) : (4, 4)
        // Viên nổi: vùng bắt kéo lên tận mép trên (hất chuột lên đỉnh màn hình vẫn mở).
        // Notch mở có cột nút tròn hai bên: rê chuột sang nút không làm notch đóng.
        let layoutStore = NotchLayoutStore.shared
        let orbL = model.expanded && !model.minimal ? layoutStore.orbInset(.left) : 0
        let orbR = model.expanded && !model.minimal ? layoutStore.orbInset(.right) : 0
        let hot = NSRect(x: f.midX - size.width / 2 + model.offsetX(wings: wl) - orbL, y: f.maxY - size.height - model.topGap,
                         width: size.width + orbL + orbR, height: size.height + model.topGap)
            .insetBy(dx: -margin.0, dy: -margin.1)
        lastHot = hot
        if projectsWantKey && !fileDragActive {
            if pressBegan, !hot.contains(mouse), !RoostMenu.shared.isNotchMenuOpen {
                setExpanded(false)
            }
            scheduleHover(leftDown ? Self.fastPoll : nil)
            return
        }

        // Thẻ thông báo đang hiện: rê chuột lên thì giữ thẻ, bấm thì chạy hành động (không mở notch).
        if let alert = model.alert, !model.expanded {
            if alert.action != .none || alert.button != nil {
                AlertClickShield.shared.show(hot)
            } else {
                AlertClickShield.shared.hide()
            }
            let inside = hot.contains(mouse)
            AlertCenter.shared.setHovering(inside)
            if inside { lastInside = Date() }
            if inside, pressBegan {
                // Nút phụ nằm ở mép phải thẻ (đệm 26 + bề rộng nút).
                AlertCenter.shared.activate(onButton: alert.button != nil && mouse.x > hot.maxX - 26 - AlertButtonZone.width)
            }
            scheduleHover(leftDown ? Self.fastPoll : Self.slowPoll)
            return
        }
        let inside = hot.contains(mouse)
        if inside {
            lastInside = Date()
            pinned = false
            if !model.expanded, !model.minimal || fileDragActive {
                if fileDragActive {
                    if settings.showTray { model.tab = .tray }
                    setExpanded(true)
                } else if settings.openMode == .click {
                    if pressBegan { setExpanded(true) }
                } else {
                    let start = hoverStart ?? Date()
                    hoverStart = start
                    let dwell = Date().timeIntervalSince(start)
                    if settings.hoverDelay < 0 ? hoverIntent(dwell: dwell) : dwell >= settings.hoverDelay {
                        setExpanded(true)
                    }
                }
            }
        } else {
            hoverStart = nil
            let now = Date()
            // Nhịp dự phòng có thể dài hơn closeGrace. Tính độ trễ từ lúc thấy chuột rời notch.
            if hoverInterval == Self.slowPoll { lastInside = now }
            if model.expanded, !pinned, !leftDown, now.timeIntervalSince(lastInside) > Self.closeGrace,
               now >= (model.racingDriverAnnouncement?.expiresAt ?? .distantPast) {
                // Không thu lại khi chuột còn giữ: đang kéo file ra khỏi khay.
                setExpanded(false)
            }
        }

        // Monitor nhận di chuyển và click ngay. Khi mở ổn định, timer chỉ dự phòng mất sự kiện.
        if leftDown || fileDragActive || (!model.expanded && hoverStart != nil) {
            scheduleHover(Self.fastPoll)
        } else if model.expanded {
            scheduleHover(inside || pinned ? Self.slowPoll : Self.fastPoll)
        } else {
            scheduleHover(nil)
        }
    }

    // MARK: - Bàn phím

    private var keyMonitor: Any?

    /// Khay đang có file được chọn (notch mở, tab khay, không có thẻ Claude).
    private var trayWantsKey: Bool {
        model.expanded && model.tab == .tray && permissions.current == nil
            && !ProjectWorkspaces.shared.panelOpen && !tray.selection.isEmpty
    }

    private var projectsWantKey: Bool {
        model.expanded && permissions.current == nil && ProjectWorkspaces.shared.panelOpen
    }

    private func syncProjectLaunchKeys() {
        // Panel không kích hoạt Roost. Phím Command có thể được chuyển cho app đang ở phía trước.
        let shouldRegister = projectsWantKey && panel.isKeyWindow && ProjectWorkspaces.shared.draft == nil
        guard projectLaunchKeysRegistered != shouldRegister else { return }
        projectLaunchKeysRegistered = shouldRegister
        for (_, key, code) in projectLaunchKeys {
            if shouldRegister {
                key.register(keyCode: code, modifiers: UInt32(cmdKey))
            } else {
                key.unregister()
            }
        }
    }

    private func updateKeyFocus() {
        guard active != nil else { return }
        defer { syncProjectLaunchKeys() }
        let isQuestion = permissions.current?.questions?.isEmpty == false || permissions.detailOpen
        // Tab Ngân hàng có ô nhập số tiền: cho phép nhận bàn phím khi bấm vào ô, nhưng không tự giành focus.
        let bank = model.expanded && VietQRStore.shared.panelOpen
        let rai = model.expanded && (RaiAssistant.shared.panelOpen || TeamLink.shared.panelOpen)
        let wantsKey = isQuestion || rai || projectsWantKey || (trayWantsKey && !TrayQuickLook.shared.isActive)
        panel.allowsKey = wantsKey
        // Quick Look đang mở (kể cả lúc còn chạy hiệu ứng hiện ra): không giành key, nếu không nó tự đóng.
        if bank, panel.isKeyWindow { keyFromBank = true }
        if (trayWantsKey || projectsWantKey), !panel.isKeyWindow, !TrayQuickLook.shared.isActive {
            panel.makeKey()
        } else if !wantsKey, !bank, panel.isKeyWindow, !(keyFromBank && model.expanded) {
            // Key có được từ màn hình Ngân hàng: chỉ trả khi notch đã thu (ẩn/hiện panel lúc đang mở = notch tắt rồi mở lại).
            keyFromBank = false
            // Trả bàn phím về app đang dùng (VS Code…) ngay khi hết câu hỏi / bỏ chọn: kích hoạt lại app đó.
            // Ẩn rồi hiện panel cũng trả được nhưng nhìn như notch tắt rồi mở lại, nên chỉ dùng khi cách trên không ăn.
            returnKeyToFrontApp()
        }
    }

    private func returnKeyToFrontApp() {
        guard !keyReturnPending else { return }
        keyReturnPending = true
        let panel = self.panel
        // Cửa sổ phụ vô hình nhận bàn phím rồi ẩn đi: macOS trả bàn phím về app đang dùng (như khi ẩn notch),
        // nhưng notch không bị ẩn nên không nháy.
        KeyHandoffPanel.shared.handOff()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            MainActor.assumeIsolated {
                self?.keyReturnPending = false
                guard panel.isKeyWindow, !panel.allowsKey, !panel.allowsBankKey else { return }
                panel.orderOut(nil)
                panel.orderFrontRegardless()
            }
        }
    }

    /// Space = Xem nhanh, Esc = bỏ chọn, ⌘A = chọn hết (trong khay).
    private func handleKey(_ event: NSEvent) -> NSEvent? {
        guard event.window === panel else { return event }
        if projectsWantKey { return handleProjectKey(event) }
        guard trayWantsKey else { return event }
        switch event.keyCode {
        case 49 where event.isARepeat:
            return nil   // giữ Space: không bật / tắt liên tục
        case 49:
            TrayQuickLook.shared.toggle(tray.visibleFiles.filter(tray.selection.contains))
            return nil
        case 53:
            tray.selection = []
            return nil
        case 0 where event.modifierFlags.contains(.command):
            tray.selection = Set(tray.visibleFiles)
            return nil
        default:
            return event
        }
    }

    private func handleProjectKey(_ event: NSEvent) -> NSEvent? {
        guard !RoostMenu.shared.isNotchMenuOpen,
              (panel.firstResponder as? NSTextView)?.hasMarkedText() != true else { return event }
        let projects = ProjectWorkspaces.shared
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if event.keyCode == UInt16(kVK_Tab), modifiers.isEmpty || modifiers == .shift {
            let backwards = modifiers == .shift
            if projects.draft != nil {
                projects.moveDraftFocus(backwards: backwards)
            } else {
                projects.moveDestination(backwards: backwards)
            }
            return nil
        }
        if modifiers.isEmpty {
            switch Int(event.keyCode) {
            case kVK_Escape:
                if projects.draft != nil { projects.cancelEdit() } else { setExpanded(false) }
                return nil
            case kVK_Return, kVK_ANSI_KeypadEnter:
                if !event.isARepeat {
                    if projects.draft != nil { projects.saveEdit() } else { projects.open(projects.keyboardDestination) }
                }
                return nil
            case kVK_UpArrow where projects.draft == nil:
                projects.moveSelection(-1)
                return nil
            case kVK_DownArrow where projects.draft == nil:
                projects.moveSelection(1)
                return nil
            default: break
            }
        }
        if modifiers == .command, projects.draft == nil {
            if let shortcut = projectLaunchKeys.first(where: { $0.code == UInt32(event.keyCode) }) {
                if !event.isARepeat { projects.open(shortcut.destination) }
                return nil
            }
            if event.keyCode == UInt16(kVK_ANSI_E) {
                if !event.isARepeat { projects.edit() }
                return nil
            }
        }
        return event
    }

    // MARK: - File bay vào khay

    private func flyIntoTray(_ urls: [URL], from point: NSPoint) {
        let model = self.model
        let screen = self.screen
        if tray.filter != .all { tray.filter = .all }
        if Theme.isF1 {
            // Ô mới tự lăn vào vị trí trong khay F1.
            urls.forEach(tray.add)
            return
        }
        let base = tray.files.count
        var gulpToken = 0
        FlyIn.run(urls: urls, from: point, on: screen, target: { [weak self] i in
            self?.traySlotPoint(base + i, model: model, screen: screen) ?? point
        }, arrive: { [weak self] url in
            guard let self else { return }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.62)) { self.tray.add(url) }
            gulpToken += 1
            let token = gulpToken
            model.gulp = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                if token == gulpToken { model.gulp = false }
            }
        })
    }

    /// Ước lượng tâm ô thứ `index` trong khay đang mở (toạ độ màn hình); ô ngoài vùng cuộn thì kẹp ở mép phải.
    private func traySlotPoint(_ index: Int, model: NotchModel, screen: NSScreen) -> NSPoint {
        let f = screen.frame
        let s = NotchModel.scale
        let cassette = Theme.isCassette
        let contentWidth = NotchModel.expandedWidth - 28
        let inner = f.midX - contentWidth / 2 * s
        let pad: CGFloat = cassette ? 18 : 20
        let tile: CGFloat = cassette ? 112 : 84
        let gap: CGFloat = cassette ? 10 : 14
        let zone: CGFloat = (cassette ? 170 : 150) + (cassette ? 14 : 16)
        let maxX = contentWidth - pad - zone - tile / 2
        let x = min(pad + 2 + CGFloat(index) * (tile + gap) + tile / 2, maxX)
        let filterBar: CGFloat = tray.filterCounts.isEmpty ? 0 : 18
        let y = model.notchSize.height + 6 + filterBar + (cassette ? 44 : 45)
        return NSPoint(x: inner + x * s, y: f.maxY - model.topGap - y * s)
    }

    // MARK: - Hover thông minh

    /// Vị trí chuột gần đây (chỉ ~0.1s cuối) để ước tốc độ.
    private var pointerSamples: [(t: TimeInterval, p: NSPoint)] = []

    private func recordPointer(_ p: NSPoint) {
        let now = ProcessInfo.processInfo.systemUptime
        pointerSamples.append((now, p))
        if let i = pointerSamples.firstIndex(where: { now - $0.t <= 0.1 }), i > 0 {
            pointerSamples.removeFirst(i)
        }
    }

    /// pt/s trên ~0.1s cuối; nil khi chưa đủ mẫu (vừa có sự kiện đầu tiên sau lúc đứng yên).
    private func pointerSpeed() -> CGFloat? {
        guard let first = pointerSamples.first, let last = pointerSamples.last else { return nil }
        let dt = last.t - first.t
        guard dt >= 0.025 else { return nil }
        return hypot(last.p.x - first.p.x, last.p.y - first.p.y) / CGFloat(dt)
    }

    /// Mở khi chuột chậm lại trên notch hoặc nán lại; lướt nhanh qua (tới icon menu bar cạnh notch) thì không.
    private func hoverIntent(dwell: TimeInterval) -> Bool {
        let speed = pointerSpeed()
        if let speed, speed < Self.intentSpeed { return true }
        if dwell >= 0.12, (speed ?? 0) < Self.dwellSpeed { return true }
        return dwell >= 0.45
    }

    private static let intentSpeed: CGFloat = 320
    private static let dwellSpeed: CGFloat = 900

    private let battery = BatteryMonitor()
    private var peekToken = 0

    private let audio = AudioDeviceMonitor()

    /// Màn hình đang toàn màn hình → notch tối giản; màn không có notch thật thì ẩn hẳn notch vẽ
    /// (trừ khi đang mở: phím tắt / Claude hỏi).
    private func applyMinimal() {
        let full = SystemMonitor.shared.fullscreenDisplays
        for slot in slots {
            let minimal = slot.screen.displayID.map(full.contains) ?? false
            if slot.model.minimal != minimal { slot.model.minimal = minimal }
            let hidden = minimal && !slot.model.expanded && slot.screen.safeAreaInsets.top == 0
            slot.panel.alphaValue = hidden ? 0 : 1
        }
    }
    private var petTimer: Timer?
    private var lastTitle: String?
    private var lastTrayCount = Int.max

    /// Hoành độ thú cưng ở lần tick gần nhất; đường chuột nhanh dùng lại, không tính bố cục.
    private var petX: CGFloat?
    private var lastMoodAt: TimeInterval = 0

    /// Mắt nhìn theo con trỏ. Có `wing` (từ tick) thì tính lại vị trí thú cưng, không thì dùng vị trí đã nhớ.
    private func updatePetLook(_ mouse: NSPoint, wing: WingLayout? = nil) {
        guard settings.showPet, active != nil else { return }
        if let wing {
            let f = screen.frame
            if model.expanded {
                petX = f.midX + (NotchModel.expandedWidth / 2 - 95) * NotchModel.scale
            } else {
                let petWing = model.petWing(for: wing)
                guard petWing > 0 else { petX = nil; return }
                let w = model.shapeSize(wings: wing).width
                petX = f.midX + model.offsetX(wings: wing) + w / 2 - model.topRadius - petWing / 2
            }
        }
        guard let petX else { return }
        PetState.shared.setLook((mouse.x - petX) / 220)
    }

    /// Mood thú cưng: Claude hỏi > có nhạc > rảnh lâu thì ngủ > ngồi chơi.
    /// Từ tick thì tối đa một lần mỗi giây, trừ khi Claude hỏi / nhạc vừa đổi; timer 30 s và đổi bài thì `force`.
    private func updatePetMood(force: Bool = false) {
        guard settings.showPet, active != nil else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let current = PetState.shared.mood
        let alert = permissions.current != nil
        let stale = (current == .alert) != alert || (!alert && (current == .dance) != media.isPlaying)
        guard force || stale || now - lastMoodAt >= 1 else { return }
        lastMoodAt = now
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState,
                                                           eventType: CGEventType(rawValue: ~0)!)
        let mood: PetMood = permissions.current != nil ? .alert
            : media.isPlaying ? .dance
            : idle > 120 ? .sleep : .idle
        if PetState.shared.mood != mood { PetState.shared.mood = mood }
        // Rái kiểu Tamagotchi: chỉ số trôi theo thời gian, có nhạc thì vui, máy rảnh thì Rái chợp mắt theo.
        if settings.petCharacter == .rai { RaiCare.shared.refresh(music: media.isPlaying, idle: idle > 120) }
    }
    private let screenshots = ScreenshotWatcher()
    private let batteryAlerts = BatteryAlerts()
    private let network = NetworkWatcher()
    private let capsLock = CapsLockWatcher()
    private let inputSource = InputSourceWatcher()
    private let downloads = DownloadsWatcher()

    /// Pin, mất mạng, Caps Lock, bộ gõ, file tải về, giữ máy thức: tất cả theo sự kiện.
    private func startSystemAlerts() {
        AlertCenter.shared.apply = { [weak self] alert in
            guard let self else { return false }
            guard let alert else {
                for slot in self.slots where slot.model.alert != nil { slot.model.alert = nil }
                AlertClickShield.shared.hide()
                return true
            }
            var shown = false
            for slot in self.slots where !slot.model.expanded && !slot.model.welcome && !slot.model.welcomePending && (!slot.model.minimal || alert.priority >= 2) {
                slot.model.alert = alert
                shown = true
            }
            if shown { self.scheduleHover(Self.fastPoll) }
            return shown
        }
        batteryAlerts.start()
        network.start()
        capsLock.onChange = { [weak self] on in self?.showPeek(.capsLock(on)) }
        inputSource.onChange = { [weak self] vi in self?.showPeek(.inputSource(vi), duration: 1.6) }
        SystemHUD.shared.show = { [weak self] hud, display in
            guard let self, display != nil || !self.model.expanded,
                  self.slots.contains(where: { slot in
                      (display == nil || slot.screen.displayID == display)
                          && !slot.model.expanded && !slot.model.minimal && slot.model.alert == nil
                          && !slot.model.welcome && !slot.model.welcomePending
                  }) else { return false }
            self.showPeek(.hud(hud), duration: 1.6, display: display)
            return true
        }
        SystemHUD.shared.start()
        PermissionWatch.shared.start()
        PRBaseWatch.shared.start()
        ClaudeHookNudge.scheduleCheck()
        capsLock.start()
        inputSource.start()
        startPortal()
        downloads.onFile = { [weak self] url in
            guard let self, self.settings.showTray else { return }
            self.tray.add(url)
            let thumb: NSImage? = ["png", "jpg", "jpeg", "heic", "gif", "webp"].contains(url.pathExtension.lowercased())
                ? NSImage(contentsOf: url) : NSWorkspace.shared.icon(forFile: url.path)
            self.showPeek(.screenshot(thumb))
        }
        AlertSettings.shared.$downloadsToTray.combineLatest(settings.$showTray).receive(on: DispatchQueue.main).sink { [weak self] on, tray in
            MainActor.assumeIsolated { self?.downloads.setEnabled(on && tray) }
        }.store(in: &cancellables)
        KeepAwake.shared.start()
        FocusTimer.shared.$session.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }.store(in: &cancellables)
        SystemMonitor.shared.$batteryPercent.combineLatest(SystemMonitor.shared.$batteryCharging)
            .receive(on: DispatchQueue.main).sink { percent, onAC in
                MainActor.assumeIsolated { KeepAwake.shared.batteryChanged(percent: percent, onAC: onAC) }
            }.store(in: &cancellables)
    }

    /// Portal: file từ iPhone bị hút vào notch thì vào khay, notch "nuốt" như khi thả file.
    private func startPortal() {
        let portal = PortalCenter.shared
        portal.addToTray = { [weak self] url in
            guard let self, self.settings.showTray else { return }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.62)) { self.tray.add(url) }
        }
        var gulpToken = 0
        portal.gulp = { [weak self] in
            guard let self else { return }
            let model = self.model
            gulpToken += 1
            let token = gulpToken
            model.gulp = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                if token == gulpToken { model.gulp = false }
            }
        }
        portal.willSave = { [weak self] url in self?.downloads.markSeen(url) }
        PortalServer.shared.sync()
    }

    private func showPeek(_ peek: NotchModel.Peek, duration: TimeInterval = 3.2, display: CGDirectDisplayID? = nil) {
        if settings.showPet {
            switch peek {
            case .charge: PetState.shared.react(.charge)
            case .audio: PetState.shared.react(.headphones)
            case .screenshot: PetState.shared.react(.surprise)
            case .unlocked: PetState.shared.react(.happy)
            case .claude: PetState.shared.react(.surprise)
            case .capsLock, .inputSource, .hud: break
            }
        }
        guard display != nil || !model.expanded else { return }
        peekToken += 1
        let token = peekToken
        for slot in slots where !slot.model.expanded && !slot.model.minimal {
            guard display == nil || slot.screen.displayID == display else { continue }
            slot.peekToken = token
            slot.model.peek = peek
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                for slot in self.slots where slot.peekToken == token { slot.model.peek = nil }
            }
        }
    }

    private var scrollMonitor: Any?
    private var scrollAccum: CGFloat = 0
    private var weekSwipe = false
    private var keyFromBank = false
    private var lastWeekShift = Date.distantPast

    /// Trả nil = đã xử lý (nuốt event), trả event = để hệ thống xử lý tiếp.
    private func handleScroll(_ event: NSEvent) -> NSEvent? {
        guard event.window === panel, model.expanded, model.tab == .media,
              permissions.current == nil, !ProjectWorkspaces.shared.panelOpen, calendar.access == .granted
        else { return event }

        // Chỉ vùng lịch: bên phải cột nhạc (340pt), dưới hàng tab.
        let mouse = NSEvent.mouseLocation
        let f = screen.frame
        let s = NotchModel.scale
        let left = f.midX + (-NotchModel.expandedWidth / 2 + 14 + 341) * s
        let top = f.maxY - model.topGap
        guard mouse.x > left, mouse.x < f.midX + NotchModel.expandedWidth / 2 * s,
              mouse.y < top - model.notchSize.height
        else { return event }

        let dx = event.scrollingDeltaX, dy = event.scrollingDeltaY
        let horizontal = abs(dx) > abs(dy)
        // Dải ngày + tiêu đề tháng (~78pt dưới hàng tab): cuộn dọc ở đây cũng đổi tuần.
        // Dưới đó là danh sách sự kiện: cuộn dọc để danh sách tự cuộn.
        let inWeekStrip = mouse.y >= top - model.notchSize.height - 78 * s
        if !horizontal && !inWeekStrip { return event }

        // Bỏ quán tính để một lần vuốt chỉ lật một tuần.
        if !event.momentumPhase.isEmpty { return nil }
        let drag = WeekDrag.shared
        let calendar = self.calendar
        // Trackpad vuốt ngang: dải 3 tuần bám theo tay; nhả tay quá 1/5 bề rộng thì lật, không thì bật về.
        // Chốt hướng ngay từ đầu cử chỉ: sự kiện "ended" không có dx nên không suy lại được.
        if event.phase == .began { scrollAccum = 0; weekSwipe = horizontal && event.hasPreciseScrollingDeltas }
        if weekSwipe {
            if event.phase == .ended || event.phase == .cancelled {
                weekSwipe = false
                if abs(drag.offset) > drag.width * 0.2 {
                    let dir = drag.offset < 0 ? 1 : -1
                    drag.page(dir) { calendar.shiftWeek(dir) }
                } else {
                    drag.settle()
                }
                return nil
            }
            scrollAccum += dx
            drag.offset = max(-drag.width, min(drag.width, scrollAccum))
            return nil
        }

        // Con lăn chuột / vuốt dọc trên dải ngày: lật từng trang.
        let scale: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 10
        scrollAccum += (horizontal ? dx : dy) * scale
        guard abs(scrollAccum) > 30, Date().timeIntervalSince(lastWeekShift) > 0.35 else { return nil }
        let dir = scrollAccum < 0 ? 1 : -1
        drag.page(dir) { calendar.shiftWeek(dir) }
        scrollAccum = 0
        lastWeekShift = Date()
        return nil
    }

    /// Đang kéo hoặc chờ mở / đóng notch.
    private static let fastPoll: TimeInterval = 1.0 / 30
    /// Rời notch bao lâu thì đóng: đủ ngắn để thấy đóng ngay, đủ dài để rê sát mép không chớp.
    private static let closeGrace: TimeInterval = 0.08
    private static let slowPoll: TimeInterval = 0.1
    private var hoverInterval: TimeInterval = 0

    private func scheduleHover(_ interval: TimeInterval?) {
        guard (interval ?? 0) != hoverInterval else { return }
        hoverInterval = interval ?? 0
        hoverTimer?.invalidate()
        hoverTimer = nil
        guard let interval else { return }
        let timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.requestTick() }  // gộp với tick theo sự kiện chuột
        }
        timer.tolerance = interval * 0.2
        hoverTimer = timer
    }

    /// Trả về chuột trái có đang giữ không; cập nhật `fileDragActive`.
    private func updateDragState() -> Bool {
        let leftDown = NSEvent.pressedMouseButtons & 1 != 0
        if leftDown {
            let pasteboard = NSPasteboard(name: .drag)
            if !wasLeftDown {
                dragCountAtMouseDown = pasteboard.changeCount
            } else if !fileDragActive, pasteboard.changeCount != dragCountAtMouseDown {
                // File, hoặc ảnh / link / chữ kéo từ app khác (khay lưu chúng thành file).
                let kinds: [NSPasteboard.PasteboardType] = [.fileURL, .png, .tiff, .URL, .string,
                                                            .init("com.apple.NSFilePromiseItemMetaData")]
                fileDragActive = pasteboard.types?.contains(where: kinds.contains) == true
            }
        } else {
            fileDragActive = false
        }
        wasLeftDown = leftDown
        return leftDown
    }

    /// Cánh lúc thu gọn của slot đang hoạt động (cùng cách tính với NotchRootView).
    private func wingLayout() -> WingLayout {
        WingLayout.resolve(settings: settings, track: media.track, calendar: calendar,
                           battery: SystemMonitor.shared.batteryPercent, height: model.notchSize.height)
    }

    // MARK: - Lời chào khi mở app

    private var welcomeToken = 0

    /// Lúc mở app: lần đầu (chưa qua màn hướng dẫn) luôn chào, sau đó theo Cài đặt.
    /// Trả về false nếu không chào (để main mở màn hướng dẫn ngay).
    func launchWelcome() -> Bool {
        let first = OnboardingWindowController.shared.needsOnboarding
        guard first || settings.welcomeOnLaunch else { return false }
        // Giữ notch trơn (không cánh, không thú cưng) tới lúc chào: thứ đầu tiên hiện ra là lời chào.
        for slot in slots { slot.model.welcomePending = true }
        // Đợi app khởi động xong (MediaRemote, CoreAudio…) để main thread rảnh: spring giãn notch không bị giật.
        tryLaunchWelcome(attempt: 0, after: 0.7)
        return true
    }

    /// Lúc khởi động có thể đang vướng (Claude đang hỏi, app toàn màn hình vừa được nhận ra): thử lại vài lần.
    private func tryLaunchWelcome(attempt: Int, after delay: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.showWelcome() { return }
                if attempt < 4 {
                    self.tryLaunchWelcome(attempt: attempt + 1, after: 0.5)
                } else {
                    NSLog("[welcome] bỏ qua: minimal=\(self.model.minimal) claude=\(self.permissions.current != nil)")
                    for slot in self.slots { slot.model.welcomePending = false }
                    AlertCenter.shared.notchCollapsed()
                    OnboardingWindowController.shared.showIfNeeded()
                }
            }
        }
    }

    @discardableResult
    func showWelcome() -> Bool {
        guard active != nil, !model.welcome, permissions.current == nil, !model.minimal else { return false }
        if model.expanded { setExpanded(false) }
        hoverStart = nil
        pinned = false
        let model = self.model
        let panel = self.panel
        if model.alert != nil { AlertCenter.shared.notchExpanded() }
        model.peek = nil
        model.onWelcomeStart = { [weak self] in self?.dismissWelcome() }
        // Cùng một lần cập nhật: notch trơn giãn thẳng thành thẻ chào.
        for slot in slots { slot.model.welcomePending = false }
        model.welcome = true
        // Nhận click cho nút "Bắt đầu" (không lấy focus: panel không thành key).
        panel.ignoresMouseEvents = false
        welcomeToken += 1
        scheduleWelcomeClose(token: welcomeToken, after: WelcomeCard.penDelay + WelcomeCard.penDuration + 4.5)
        return true
    }

    /// Tự thu sau vài giây; chuột còn trên thẻ thì đợi thêm.
    private func scheduleWelcomeClose(token: Int, after seconds: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.welcomeToken == token, self.model.welcome else { return }
                if self.mouseOnWelcome() {
                    self.scheduleWelcomeClose(token: token, after: 1)
                } else {
                    self.dismissWelcome()
                }
            }
        }
    }

    private func mouseOnWelcome() -> Bool {
        let size = model.shapeSize(wings: .none)
        let f = screen.frame
        return NSRect(x: f.midX - size.width / 2, y: f.maxY - size.height - model.topGap,
                      width: size.width, height: size.height + model.topGap).contains(NSEvent.mouseLocation)
    }

    private func dismissWelcome() {
        guard model.welcome else { return }
        welcomeToken += 1
        model.welcome = false
        model.onWelcomeStart = nil
        panel.ignoresMouseEvents = !model.expanded
        // Chuột đang ở trên notch: không mở ngay lúc thẻ vừa thu, phải rê lại.
        hoverStart = nil
        lastInside = Date()
        AlertCenter.shared.notchCollapsed()
        OnboardingWindowController.shared.showIfNeeded()
    }

    private func setExpanded(_ value: Bool) {
        hoverStart = nil
        if value, !model.expanded {
            Stats.shared.bump(.notchOpen)
            if TeamLink.shared.parked {
                TeamLink.shared.close(animated: false, sync: false)
                model.tall = false
            }
            Haptics.tap(.levelChange)
            // "Khi mở notch": tab cố định. Kéo file (khay) và Claude hỏi vẫn được ưu tiên.
            if !fileDragActive, permissions.current == nil {
                if Theme.isF1 && settings.showCalendar && calendar.meetingRadio != nil {
                    model.tab = .media
                    calendar.resetToToday()
                } else if let tab = settings.openTab.tab, settings.enabledTabs.contains(tab) {
                    model.tab = tab
                }
            }
        }
        if model.expanded != value { expandGeneration += 1 }
        model.expanded = value
        let generation = expandGeneration
        if value {
            AlertClickShield.shared.hide()
            if model.alert != nil { for slot in slots { slot.model.alert = nil } }
            AlertCenter.shared.notchExpanded()
        } else {
            AlertCenter.shared.notchCollapsed()
        }
        applyMinimal()
        if !value {
            pinned = false
            if model.racingDriverAnnouncement != nil { model.racingDriverAnnouncement = nil }
            if RoostMenu.shared.isNotchMenuOpen { RoostMenu.shared.close() }
            if VietQRStore.shared.panelOpen { VietQRStore.shared.panelOpen = false }
            if ChirpClient.shared.panelOpen { ChirpClient.shared.panelOpen = false }
            if LiveActivityCenter.shared.panelOpen { LiveActivityCenter.shared.panelOpen = false }
            ProjectWorkspaces.shared.close()
            syncProjectLaunchKeys()
            RaiAssistant.shared.close()
            // Màn TeamLink thu cùng notch, chỉ cất đi; tắt lúc notch mở lại (đổi gì ngay sau khi thu là notch nháy).
            if TeamLink.shared.panelOpen { TeamLink.shared.parked = true }
            model.dropTargeted = false
            if !tray.selection.isEmpty { tray.selection = [] }
            // Đợi hiệu ứng đóng chạy xong mới đưa lịch về hôm nay (tránh vẽ lại giữa chừng).
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                MainActor.assumeIsolated {
                    // Đã mở lại (dù đóng tiếp) trong lúc chờ: không vẽ lại lịch giữa lần đóng sau.
                    guard let self, self.expandGeneration == generation, !self.model.expanded else { return }
                    self.calendar.resetToToday()
                }
            }
        }
        panel.ignoresMouseEvents = !value
    }
}

/// Cửa sổ 1×1 vô hình: lấy bàn phím khỏi notch rồi ẩn ngay, để macOS trả bàn phím về app đang dùng
/// mà không phải ẩn/hiện cửa sổ notch (ẩn notch = nhìn như notch tắt rồi mở lại).
@MainActor
final class KeyHandoffPanel: NSPanel {
    static let shared = KeyHandoffPanel()

    private init() {
        super.init(contentRect: NSRect(x: -10, y: -10, width: 1, height: 1),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        alphaValue = 0
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        sharingType = .none
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    func handOff() {
        orderFrontRegardless()
        makeKey()
        DispatchQueue.main.async { [weak self] in self?.orderOut(nil) }
    }
}

// MARK: - Chụp ảnh giao diện (ROOST_SNAPSHOT_DIR)

extension NotchController {
    private typealias SnapshotStep = (name: String, apply: () -> Void)

    /// Chụp notch thu gọn và từng tab đang bật (trừ Gương: không bật camera) cho mọi giao diện ra PNG, rồi thoát.
    /// Giao diện đổi bằng miền tạm của UserDefaults (argumentDomain), không ghi vào cài đặt của người dùng.
    func runSnapshots(to dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let tabs = settings.enabledTabs.filter { $0 != .mirror }
        var steps: [SnapshotStep] = []
        for theme in Theme.allCases {
            steps.append(("\(theme.rawValue)-collapsed", { [weak self] in
                guard let self else { return }
                Self.overrideTheme(theme)
                self.pinned = false
                if self.model.expanded { self.setExpanded(false) }
                self.rebuildRootView()
            }))
            for tab in tabs {
                steps.append(("\(theme.rawValue)-\(tab.rawValue)", { [weak self] in
                    guard let self else { return }
                    self.model.tab = tab
                    self.pinned = true  // chuột không ở trên notch: giữ mở
                    if !self.model.expanded { self.setExpanded(true) }
                }))
            }
        }
        NSLog("[snapshot] \(steps.count) shots → \(dir.path)")
        runSnapshotSteps(steps[...], dir: dir)
    }

    private func runSnapshotSteps(_ steps: ArraySlice<SnapshotStep>, dir: URL) {
        guard let step = steps.first else {
            Self.overrideTheme(nil)
            NSLog("[snapshot] done")
            NSApp.terminate(nil)
            return
        }
        step.apply()
        // Đợi spring mở / đổi tab chạy xong rồi mới chụp.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                if let view = self.panel.contentView {
                    ViewSnapshot.writePNG(view, to: dir.appendingPathComponent(step.name + ".png"))
                }
                self.runSnapshotSteps(steps.dropFirst(), dir: dir)
            }
        }
    }

    /// nil = bỏ ghi đè, trở về giao diện trong cài đặt.
    private static func overrideTheme(_ theme: Theme?) {
        var args = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        args["theme"] = theme?.rawValue
        UserDefaults.standard.setVolatileDomain(args, forName: UserDefaults.argumentDomain)
    }
}
