// A local credit is display text, never a provider capability, markup, or URL to execute.
import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

public enum LocalSceneryCredits {
    public static func read(from root:URL)->String? {
        guard root.isFileURL else {return nil}
        let file=root.appendingPathComponent("CREDITS.txt")
        let fd=open(file.path,O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd>=0 else {return nil}
        let handle=FileHandle(fileDescriptor:fd,closeOnDealloc:true)
        defer {try? handle.close()}
        var info=stat()
        guard fstat(fd,&info)==0,(info.st_mode & S_IFMT)==S_IFREG,info.st_nlink==1,
              (1...8192).contains(info.st_size),
              let bytes=try? handle.read(upToCount:Int(info.st_size)+1),bytes.count==Int(info.st_size),
              let raw=String(data:bytes,encoding:.utf8) else {return nil}
        guard raw.unicodeScalars.allSatisfy({scalar in
            if scalar=="\n" || scalar=="\r" || scalar=="\t" {return true}
            return scalar.properties.generalCategory != .control && scalar.properties.generalCategory != .format
        }) else {return nil}
        let text=raw.replacingOccurrences(of:"\r\n",with:"\n").replacingOccurrences(of:"\r",with:"\n")
        return text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty ? nil:text
    }
}
