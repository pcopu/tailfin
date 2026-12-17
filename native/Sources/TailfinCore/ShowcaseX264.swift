import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// The pinned original PNG / optional JPEG draft pipe and video-only x264 options.
public enum ShowcaseX264 {
    public static func peakMegabits(_ policy:ShowcaseExportPolicy)->Int {
        let pixels=Double(policy.width*policy.height)
        return Int(floor(max(16,min(156,41*pow(pixels/2073600,0.71)*pow(Double(policy.fps)/60,0.54)))+0.5))
    }
    public static func arguments(_ policy:ShowcaseExportPolicy,destination:URL,frame:ShowcaseSourceFrame = .losslessPNG)->[String] {
        let peak=peakMegabits(policy)
        let f="scale=out_color_matrix=bt709:out_range=tv,format=yuv420p,setparams=range=tv:color_primaries=bt709:color_trc=bt709:colorspace=bt709"
        return ["-y","-f","image2pipe","-vcodec",frame.ffmpegDecoder,"-framerate",String(policy.fps),"-i","-","-vf",f,
                "-an","-c:v","libx264","-profile:v","high","-preset","slow","-crf","16","-maxrate","\(peak)M",
                "-bufsize","\(2*peak)M","-g",String(policy.fps*2),"-pix_fmt","yuv420p","-color_range","tv",
                "-color_primaries","bt709","-color_trc","bt709","-colorspace","bt709","-movflags","+faststart",destination.path]
    }

    static func admits(_ frame:Data,format:ShowcaseSourceFrame,dimensions:SIMD2<Int>)->Bool {
        guard (8...64_000_000).contains(frame.count) else {return false}
        if format == .losslessPNG {return frame.prefix(8)==Data([137,80,78,71,13,10,26,10])}
        // Accept exactly one bounded 8-bit three-channel baseline/progressive
        // frame, not a header-only fragment, concatenated MJPEG or wrong size.
        return frame.withUnsafeBytes { storage in
            let bytes=storage.bindMemory(to:UInt8.self),end=bytes.count
            guard bytes[0]==0xff,bytes[1]==0xd8 else {return false}
            var i=2,frameHeader=false,scans=0
            while i<end {
                guard bytes[i]==0xff else {return false}
                while i<end && bytes[i]==0xff {i+=1}
                guard i<end else {return false}
                let marker=bytes[i];i+=1
                if marker==0xd9 {return frameHeader && scans>0 && i==end}
                guard marker>=0xc0,marker != 0xd8,!(0xd0...0xd7).contains(marker),
                      i+1<end else {return false}
                let length=Int(bytes[i])*256+Int(bytes[i+1])
                guard length>=2,length<=end-i else {return false}
                let finish=i+length
                if marker==0xc0 || marker==0xc2 {
                    guard !frameHeader,scans==0,length==17,bytes[i+2]==8,bytes[i+7]==3 else {return false}
                    let h=Int(bytes[i+3])*256+Int(bytes[i+4]),w=Int(bytes[i+5])*256+Int(bytes[i+6])
                    guard SIMD2(w,h)==dimensions else {return false}
                    frameHeader=true
                } else if (0xc0...0xcf).contains(marker),marker != 0xc4 {
                    return false
                }
                if marker==0xda {
                    guard frameHeader,length>=8,scans<32 else {return false}
                    let components=Int(bytes[i+2])
                    guard (1...3).contains(components),length==6+2*components else {return false}
                }
                i=finish
                if marker==0xda {
                    scans+=1;let scanStart=i
                    while i<end {
                        if bytes[i] != 0xff {i+=1;continue}
                        var p=i+1
                        while p<end && bytes[p]==0xff {p+=1}
                        guard p<end else {return false}
                        let after=bytes[p]
                        if after==0 || (0xd0...0xd7).contains(after) {i=p+1;continue}
                        break
                    }
                    guard i>scanStart else {return false}
                }
            }
            return false
        }
    }

    public enum Issue:LocalizedError {
        case executable,stage,input,sequence,timeout,failed
        public var errorDescription:String? {
            switch self {
            case .executable:"Choose an existing local executable named ffmpeg with libx264."
            case .stage:"The source showcase requires a fresh private encoding stage."
            case .input:"The showcase did not receive one bounded frame of the expected source format and dimensions."
            case .sequence:"The showcase could not send the next frame."
            case .timeout:"The showcase encoder stopped accepting frames."
            case .failed:"The local ffmpeg encoder did not finish successfully."
            }
        }
    }
}

/// Single-frame backpressure for an explicitly supplied local ffmpeg process.
/// No shell, downloads, user-supplied encoder flags, or full sequence in memory.
public final class ShowcaseX264Pipe:@unchecked Sendable {
    private enum State {case waiting,sending,ending,completed,stopped}
    private let process:Process, socket:FileHandle, diagnostic:FileHandle
    private let queue=DispatchQueue(label:"tailfin.showcase.x264"),lock=NSLock()
    private let frameFormat:ShowcaseSourceFrame,dimensions:SIMD2<Int>
    private var state=State.waiting
    public var ready:Bool {lock.withLock {state == .waiting && process.isRunning}}
    public var running:Bool {process.isRunning}

    public init(executable:URL,policy:ShowcaseExportPolicy,stage:URL,frame:ShowcaseSourceFrame = .losslessPNG)throws {
        let tools=executable.standardizedFileURL
        let binary=tools.resolvingSymlinksInPath()
        let files=FileManager.default
        guard tools.isFileURL,tools.lastPathComponent=="ffmpeg",files.isExecutableFile(atPath:binary.path),
              try binary.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile==true else {throw ShowcaseX264.Issue.executable}
        let info=try stage.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey])
        let output=stage.appendingPathComponent("output.mp4"),log=stage.appendingPathComponent("ffmpeg.stderr")
        guard stage.isFileURL,info.isDirectory==true,info.isSymbolicLink != true,
              stage.resolvingSymlinksInPath()==stage,try files.contentsOfDirectory(atPath:stage.path).isEmpty,
              files.createFile(atPath:log.path,contents:nil,attributes:[.posixPermissions:0o600]) else {throw ShowcaseX264.Issue.stage}
        let diagnostic=try FileHandle(forWritingTo:log)
        var pair=[Int32](repeating:-1,count:2)
        #if canImport(Darwin)
        let socketType=SOCK_STREAM
        #else
        let socketType=Int32(SOCK_STREAM.rawValue)
        #endif
        guard socketpair(AF_UNIX,socketType,0,&pair)==0 else {throw ShowcaseX264.Issue.stage}
        let socket=FileHandle(fileDescriptor:pair[0],closeOnDealloc:true)
        let child=FileHandle(fileDescriptor:pair[1],closeOnDealloc:true)
        defer {try? child.close()}
        guard fcntl(socket.fileDescriptor,F_SETFD,FD_CLOEXEC)>=0,
              fcntl(child.fileDescriptor,F_SETFD,FD_CLOEXEC)>=0 else {throw ShowcaseX264.Issue.stage}
        #if canImport(Darwin)
        var enabled:Int32=1
        guard setsockopt(socket.fileDescriptor,SOL_SOCKET,SO_NOSIGPIPE,&enabled,socklen_t(MemoryLayout<Int32>.size))==0
        else {throw ShowcaseX264.Issue.stage}
        #endif
        guard fcntl(socket.fileDescriptor,F_SETFL,O_NONBLOCK)>=0 else {throw ShowcaseX264.Issue.stage}
        let process=Process()
        process.executableURL=binary
        process.currentDirectoryURL=stage;process.environment=["LC_ALL":"C"]
        process.arguments=["-nostdin","-hide_banner","-loglevel","error"]+ShowcaseX264.arguments(policy,destination:output,frame:frame)
        process.standardInput=child;process.standardOutput=FileHandle.nullDevice;process.standardError=diagnostic
        try process.run()
        self.process=process;self.socket=socket;self.diagnostic=diagnostic
        self.frameFormat=frame;dimensions=SIMD2(policy.width,policy.height)
    }

    public func append(_ frame:Data,finished:@escaping @Sendable (Result<Void,Error>)->Void) throws {
        guard ShowcaseX264.admits(frame,format:frameFormat,dimensions:dimensions) else {throw ShowcaseX264.Issue.input}
        guard lock.withLock({if state != .waiting || !process.isRunning {return false};state = .sending;return true})
        else {throw ShowcaseX264.Issue.sequence}
        queue.async {
            do {
                try self.send(frame)
                guard self.lock.withLock({if self.state != .sending {return false};self.state = .waiting;return true})
                else {throw ShowcaseX264.Issue.sequence}
                finished(.success(()))
            } catch { self.cancel();finished(.failure(error)) }
        }
    }

    private func send(_ data:Data)throws {
        let fd=socket.fileDescriptor,until=ProcessInfo.processInfo.systemUptime+18
        #if canImport(Darwin)
        let flags:Int32=0
        #else
        let flags=Int32(MSG_NOSIGNAL)
        #endif
        try data.withUnsafeBytes { bytes in
            guard let head=bytes.baseAddress else {throw ShowcaseX264.Issue.input}
            var offset=0
            while offset<bytes.count {
                guard ProcessInfo.processInfo.systemUptime<until else {throw ShowcaseX264.Issue.timeout}
                guard process.isRunning,lock.withLock({state == .sending}) else {throw ShowcaseX264.Issue.sequence}
                #if canImport(Darwin)
                let n=Darwin.send(fd,head.advanced(by:offset),bytes.count-offset,flags)
                #else
                let n=Glibc.send(fd,head.advanced(by:offset),bytes.count-offset,flags)
                #endif
                if n>0 {offset+=n;continue}
                if n<0 && errno==EINTR {continue}
                guard n<0 && (errno==EAGAIN || errno==EWOULDBLOCK) else {throw ShowcaseX264.Issue.sequence}
                var next=pollfd(fd:fd,events:Int16(POLLOUT),revents:0)
                let available=poll(&next,1,250)
                if available<0 && errno==EINTR {continue}
                guard available>=0,next.revents & Int16(POLLERR|POLLHUP|POLLNVAL)==0 else {throw ShowcaseX264.Issue.sequence}
            }
        }
    }

    public func finish(_ completed:@escaping @Sendable (Result<Void,Error>)->Void) throws {
        guard lock.withLock({if state != .waiting {return false};state = .ending;return true})
        else {throw ShowcaseX264.Issue.sequence}
        queue.async {
            _=shutdown(self.socket.fileDescriptor,Int32(SHUT_WR))
            self.process.waitUntilExit()
            try? self.diagnostic.close()
            let ok=self.lock.withLock {
                guard self.state == .ending,self.process.terminationReason == .exit,self.process.terminationStatus==0 else {return false}
                self.state = .completed;return true
            }
            completed(ok ? .success(()):.failure(ShowcaseX264.Issue.failed))
        }
    }

    public func cancel() {
        let active=lock.withLock {
            guard state != .completed,state != .stopped else {return false}
            state = .stopped;return true
        }
        guard active else {return}
        _=shutdown(socket.fileDescriptor,Int32(SHUT_RDWR))
        if process.isRunning {process.terminate()}
    }

    deinit {cancel()}
}
