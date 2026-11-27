import Foundation
import IOKit.hid

public enum AlloyFPSError: LocalizedError, Equatable {
    case busy
    case notPermitted
    case io(IOReturn)
    case noResponse

    public var errorDescription: String? {
        switch self {
        case .busy: "Otro programa está usando el teclado. ¿OpenRGB está abierto?"
        case .notPermitted: "macOS no permite acceder al teclado. Revisa Monitorización de entrada en Ajustes del Sistema."
        case .io(let code): String(format: "Error de comunicación con el teclado (0x%08X).", code)
        case .noResponse: "El teclado no respondió."
        }
    }
}

/// Conexión con la interfaz de control del teclado.
///
/// Todas las operaciones se serializan en una cola propia: se pueden llamar desde
/// cualquier hilo y los callbacks vuelven en la cola principal.
public final class AlloyFPSDevice: @unchecked Sendable {
    let device: IOHIDDevice
    private let queue = DispatchQueue(label: "Keyglow.AlloyFPSDevice")

    private let previewLock = NSLock()
    private var pendingPreview: KeyColors?
    private var previewScheduled = false

    /// Se llama (en el hilo principal) cuando se cambia de perfil desde el teclado.
    public var onProfileSwitch: ((Int) -> Void)?
    private let reportBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
    private var listening = false

    // Solo se usan dentro de `queue`.
    private var heldFrame: KeyColors?
    private var lastDirectSend = DispatchTime.now()
    private var keepAlive: DispatchSourceTimer?

    /// En modo directo el teclado vuelve a su perfil si deja de recibir colores
    /// durante un segundo o dos, así que reenviamos el último cuadro.
    private static let keepAliveInterval = DispatchTimeInterval.milliseconds(300)

    init(device: IOHIDDevice) throws {
        self.device = device
        let r = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone))
        switch r {
        case kIOReturnSuccess: break
        case kIOReturnExclusiveAccess: throw AlloyFPSError.busy
        case kIOReturnNotPermitted: throw AlloyFPSError.notPermitted
        default: throw AlloyFPSError.io(r)
        }
    }

    deinit {
        keepAlive?.cancel()
        if listening {
            IOHIDDeviceRegisterInputReportCallback(device, reportBuffer, 64, nil, nil)
            IOHIDDeviceUnscheduleFromRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        }
        IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
        reportBuffer.deallocate()
    }

    /// Empieza a escuchar los avisos del teclado. Llamar desde el hilo principal.
    /// Solo se interpretan los cambios de perfil: el resto (incluidas las teclas) se descarta.
    public func startListening() {
        guard !listening else { return }
        listening = true
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputReportCallback(device, reportBuffer, 64, { ctx, _, _, _, _, report, length in
            guard let ctx else { return }
            let me = Unmanaged<AlloyFPSDevice>.fromOpaque(ctx).takeUnretainedValue()
            let bytes = Array(UnsafeBufferPointer(start: report, count: length))
            if let profile = FPSProtocol.parseProfileSwitch(bytes) {
                me.onProfileSwitch?(profile)
            }
        }, ctx)
        IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
    }

    // MARK: - API

    /// Lee qué perfil (1–3) está activo en el teclado.
    public func activeProfile(_ completion: @escaping (Result<Int, Error>) -> Void) {
        run(completion) {
            try self.send(FPSProtocol.query())
            usleep(80_000)
            guard let p = FPSProtocol.parseActiveProfile(try self.getFeature()) else {
                throw AlloyFPSError.noResponse
            }
            return p
        }
    }

    /// Activa un perfil guardado (y sale del modo directo).
    public func select(profile: Int, _ completion: @escaping (Result<Void, Error>) -> Void = { _ in }) {
        run(completion) {
            self.endPreview()
            try self.send(FPSProtocol.query(profile: profile))
            usleep(100_000)
            try self.send(FPSProtocol.selectProfile(profile))
            usleep(100_000)
        }
    }

    /// Igual que `select`, pero bloquea hasta terminar. Para usar al cerrar la app.
    public func selectNow(profile: Int) {
        queue.sync {
            self.endPreview()
            try? self.send(FPSProtocol.query(profile: profile))
            usleep(100_000)
            try? self.send(FPSProtocol.selectProfile(profile))
        }
    }

    /// Guarda los colores en la memoria del teclado. Quedan aunque se desconecte.
    public func write(profile: Int, colors: KeyColors, brightness: Int,
                      _ completion: @escaping (Result<Void, Error>) -> Void) {
        run(completion) {
            self.endPreview()
            for packet in FPSProtocol.writeProfile(profile, colors: colors, brightness: brightness) {
                try self.send(packet)
                usleep(packet[1] == FPSProtocol.Command.setColor.rawValue ? 50_000 : 100_000)
            }
        }
    }

    /// Cambia solo el brillo de un perfil guardado, reescribiendo su efecto estático.
    /// `colors` debe ser lo que el perfil tiene guardado (define el color base y si es por tecla).
    /// No interrumpe la vista previa. Con `wait` bloquea hasta terminar (para usar al cerrar la app).
    public func setBrightness(profile: Int, savedColors colors: KeyColors, brightness: Int, wait: Bool = false) {
        let packet = FPSProtocol.staticEffect(profile: profile, base: colors.dominantColor,
                                              perKey: Set(colors.values).count > 1, brightness: brightness)
        let work = {
            for _ in 0..<2 {
                try? self.send(packet)
                usleep(100_000)
            }
        }
        if wait { queue.sync(execute: work) } else { queue.async(execute: work) }
    }

    /// Muestra colores al instante (modo directo, no se guardan) y los mantiene
    /// en el teclado hasta `stopPreview`, `select` o `write`.
    /// Las llamadas seguidas se agrupan: solo se envía el último cuadro.
    public func preview(_ colors: KeyColors) {
        previewLock.lock()
        pendingPreview = colors
        let shouldSchedule = !previewScheduled
        previewScheduled = true
        previewLock.unlock()
        guard shouldSchedule else { return }

        queue.async {
            while true {
                self.previewLock.lock()
                guard let frame = self.pendingPreview else {
                    self.previewScheduled = false
                    self.previewLock.unlock()
                    return
                }
                self.pendingPreview = nil
                self.previewLock.unlock()
                self.heldFrame = frame
                self.sendDirect(frame)
                self.startKeepAlive()
            }
        }
    }

    /// Deja de sostener la vista previa. El teclado vuelve solo a su perfil.
    public func stopPreview() {
        queue.async { self.endPreview() }
    }

    // MARK: - Vista previa (dentro de `queue`)

    private func endPreview() {
        previewLock.lock()
        pendingPreview = nil
        previewLock.unlock()
        heldFrame = nil
        keepAlive?.cancel()
        keepAlive = nil
    }

    private func sendDirect(_ frame: KeyColors) {
        for packet in FPSProtocol.directFrame(frame) {
            try? send(packet)
            usleep(4_000)
        }
        lastDirectSend = .now()
    }

    private func startKeepAlive() {
        guard keepAlive == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + Self.keepAliveInterval, repeating: Self.keepAliveInterval)
        timer.setEventHandler { [weak self] in
            guard let self, let frame = self.heldFrame,
                  DispatchTime.now() > self.lastDirectSend + .milliseconds(250) else { return }
            self.sendDirect(frame)
        }
        timer.resume()
        keepAlive = timer
    }

    // MARK: - E/S

    private func run<T>(_ completion: @escaping (Result<T, Error>) -> Void, _ work: @escaping () throws -> T) {
        queue.async {
            let result = Result { try work() }
            DispatchQueue.main.async { completion(result) }
        }
    }

    private func send(_ packet: [UInt8]) throws {
        let r = packet.withUnsafeBufferPointer { buf in
            IOHIDDeviceSetReport(device, kIOHIDReportTypeFeature, CFIndex(packet[0]), buf.baseAddress!, buf.count)
        }
        guard r == kIOReturnSuccess else { throw AlloyFPSError.io(r) }
    }

    private func getFeature() throws -> [UInt8] {
        var out = [UInt8](repeating: 0, count: FPSProtocol.reportLength)
        var len = CFIndex(out.count)
        let r = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, CFIndex(FPSProtocol.reportID), &out, &len)
        guard r == kIOReturnSuccess else { throw AlloyFPSError.io(r) }
        return Array(out.prefix(len))
    }
}

/// Detecta cuándo se conecta o desconecta el teclado.
public final class AlloyFPSMonitor {
    public enum State {
        case disconnected
        case connected(AlloyFPSDevice)
        case failed(Error)
    }

    public var onChange: ((State) -> Void)?
    public private(set) var state: State = .disconnected

    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private var current: IOHIDDevice?

    public init() {}

    public func start() {
        let match: [String: Any] = [
            kIOHIDVendorIDKey: FPSProtocol.vendorID,
            kIOHIDProductIDKey: FPSProtocol.productID,
        ]
        IOHIDManagerSetDeviceMatching(manager, match as CFDictionary)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { ctx, _, _, device in
            Unmanaged<AlloyFPSMonitor>.fromOpaque(ctx!).takeUnretainedValue().added(device)
        }, ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { ctx, _, _, device in
            Unmanaged<AlloyFPSMonitor>.fromOpaque(ctx!).takeUnretainedValue().removed(device)
        }, ctx)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        // No abrimos el manager: solo queremos avisos de conexión. La interfaz de
        // control se abre por separado y en modo compartido.
    }

    /// Reintenta abrir el teclado (por ejemplo, después de cerrar OpenRGB).
    public func retry() {
        guard let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> else { return }
        current = nil
        devices.forEach(added)
    }

    private func added(_ device: IOHIDDevice) {
        let featureSize = IOHIDDeviceGetProperty(device, kIOHIDMaxFeatureReportSizeKey as CFString) as? Int ?? 0
        guard featureSize >= FPSProtocol.reportLength, current == nil else { return }
        do {
            let d = try AlloyFPSDevice(device: device)
            current = device
            update(.connected(d))
        } catch {
            update(.failed(error))
        }
    }

    private func removed(_ device: IOHIDDevice) {
        guard let current, CFEqual(current, device) else { return }
        self.current = nil
        update(.disconnected)
    }

    private func update(_ s: State) {
        state = s
        onChange?(s)
    }
}
