import Cocoa
let args = CommandLine.arguments
func runBench() throws {
    guard args.count >= 6,let w=Int(args[2]),let h=Int(args[3]),let frames=Int(args[4]),
          (32...8192).contains(w), (32...8192).contains(h), (1...3600).contains(frames) else {
        throw RenderError(message:"--benchmark WIDTH HEIGHT FRAMES OUTPUT.png [PRESET] [QUALITY] [FISH PER SPECIES] [YAW] [PITCH] [ZOOM]")
    }
    var settings = Settings().scene(args.count>6 ? (Int(args[6]) ?? 0):0)
    settings.quality = args.count>7 ? (Int(args[7]) ?? 1) : 1
    if args.count>8, let count=Int(args[8]) { settings.counts=Array(repeating:count,count:16) }
    if args.count>9,let yaw=Double(args[9]) { settings.yaw=yaw }
    if args.count>10,let pitch=Double(args[10]) { settings.pitch=pitch }
    if args.count>11,let zoom=Double(args[11]) { settings.zoom=zoom }
    if args[1] == "--swim" { settings.fps=60 }
    settings = try settings.validated()
    let renderer=try Renderer(settings)
    try renderer.renderPhoto(settings,width:w,height:h,url:URL(fileURLWithPath:args[5]),samples:frames,stream:args[1] != "--benchmark",orbit:args[1] == "--frames")
}
if args.count>1 && ["--benchmark","--frames","--swim"].contains(args[1]) {
    do { try runBench() } catch { print(error.localizedDescription); exit(1) }
}
else {
    let app=NSApplication.shared
    let controller=Application()
    app.setActivationPolicy(.accessory)
    app.delegate=controller
    app.run()
}
