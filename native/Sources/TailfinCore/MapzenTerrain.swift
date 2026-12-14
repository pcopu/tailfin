import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Explicit opt-in, anonymous AWS Open Data Mapzen tile reader.
public enum MapzenTerrain {
    public static let zoomRange=0...15
    public static let requestBudgetMS=15_000.0
    public static let attribution="Elevation: Mapzen Terrain Tiles / AWS Open Data (see source credits)"
    public static let credits=URL(string:"https://github.com/tilezen/joerd/blob/master/docs/attribution.md")!
    public static let source=URL(string:"https://registry.opendata.aws/terrain-tiles/")!
    public enum Issue:Error {case invalid,response(Int,String,Int64),tooLarge}
    public typealias Transport=@Sendable(URL,Double) async throws->Data

    public static func endpoints(_ tile:TerrainStream.Address)throws->(URL,URL) {
        guard zoomRange.contains(tile.zoom),(0..<(1<<tile.zoom)).contains(tile.x),(0..<(1<<tile.zoom)).contains(tile.y) else {throw Issue.invalid}
        let suffix="terrarium/\(tile.zoom)/\(tile.x)/\(tile.y).png"
        return (URL(string:"https://s3.amazonaws.com/elevation-tiles-prod/"+suffix)!,
                URL(string:"https://elevation-tiles-prod.s3.amazonaws.com/"+suffix)!)
    }
    public static func read(_ tile:TerrainStream.Address,transport:@escaping Transport=download) async throws->TerrariumTile? {
        try await readRGB(tile,transport:transport).flatMap {TerrariumTile(rgb:Array($0),stride:3)}
    }
    public static func readRGB(_ tile:TerrainStream.Address,transport:@escaping Transport=download) async throws->Data? {
        let (primary,alternate)=try endpoints(tile)
        let result=try await TerrainSourceCascade.read(.init(address:tile,layer:.elevation),budgetMS:requestBudgetMS,
          primary:{_,ms in try await decode(primary,ms,transport)},
          alternate:{_,ms in try await decode(alternate,ms,transport)})
        return result?.data
    }
    private static func decode(_ url:URL,_ ms:Double,_ transport:Transport)async throws->Data {
        let png=try await transport(url,ms)
        do {return try TerrariumPNG.decode(png)}
        catch {throw TerrainSourceCascade.Issue.malformed}
    }
    /// A single serial request, no cookies, credentials, redirects or persisted HTTP cache.
    public static let download:Transport={ url,ms in
        guard url.scheme=="https",url.user==nil,url.password==nil,url.query==nil,url.fragment==nil,url.port==nil,
              ["s3.amazonaws.com","elevation-tiles-prod.s3.amazonaws.com"].contains(url.host ?? ""),
              url.path.contains("/terrarium/") else {throw Issue.invalid}
        return try await SceneryPNGTransport.request(url,timeoutMS:ms)
    }
}

/// Shared session keeps per-host concurrency bounded and transports never survive a request's byte cap.
enum SceneryPNGTransport {
    private static let delegate=Receiver()
    private static let client:URLSession={
        let config=URLSessionConfiguration.ephemeral
        config.httpCookieStorage=nil;config.urlCredentialStorage=nil;config.urlCache=nil
        config.timeoutIntervalForResource=15
        config.httpMaximumConnectionsPerHost=1
        let queue=OperationQueue();queue.maxConcurrentOperationCount=1
        return URLSession(configuration:config,delegate:delegate,delegateQueue:queue)
    }()
    static func request(_ url:URL,timeoutMS:Double) async throws->Data {
        var request=URLRequest(url:url,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:timeoutMS/1000)
        request.httpShouldHandleCookies=false
        request.setValue("TailfinNative/1 (github.com/pcopu/tailfin)",forHTTPHeaderField:"User-Agent")
        request.setValue("image/png",forHTTPHeaderField:"Accept")
        return try await self.request(request,allowJPEG:false)
    }
    static func request(_ request:URLRequest,allowJPEG:Bool) async throws->Data {
        try Task.checkCancellation()
        let ticket=Ticket()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let task=client.dataTask(with:request)
                delegate.register(task,allowJPEG:allowJPEG,continuation:continuation)
                ticket.start(task)
            }
        } onCancel: {ticket.cancel()}
    }
    private final class Ticket:@unchecked Sendable {
        private let lock=NSLock()
        private var cancelled=false,task:URLSessionTask?
        func start(_ t:URLSessionTask) {
            lock.lock();task=t;let cancelled=cancelled;lock.unlock()
            if cancelled {t.cancel()} else {t.resume()}
        }
        func cancel() {
            lock.lock();cancelled=true;let task=task;lock.unlock()
            task?.cancel()
        }
    }
    private final class Receiver:NSObject,URLSessionDataDelegate,@unchecked Sendable {
        private struct Transfer {
            let continuation:CheckedContinuation<Data,Error>
            let allowJPEG:Bool
            var body=Data(),failure:Error?
        }
        private let lock=NSLock()
        private var transfers=[Int:Transfer]()
        func register(_ task:URLSessionTask,allowJPEG:Bool,continuation:CheckedContinuation<Data,Error>) {
            lock.lock();transfers[task.taskIdentifier]=Transfer(continuation:continuation,allowJPEG:allowJPEG);lock.unlock()
        }
        func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,completionHandler:@escaping (URLRequest?)->Void) {
            completionHandler(nil)
        }
        func urlSession(_ session:URLSession,dataTask:URLSessionDataTask,didReceive response:URLResponse,completionHandler:@escaping (URLSession.ResponseDisposition)->Void) {
            // Some HTTPS proxies expose a body-less CONNECT acknowledgement before
            // the origin response. The decoder still requires signature, chunks, CRC and exact scan size.
            lock.lock();let jpeg=transfers[dataTask.taskIdentifier]?.allowJPEG==true;lock.unlock()
            let png=response.mimeType=="image/png" || (jpeg && response.mimeType=="image/jpeg") || (!jpeg && response.mimeType==nil && response.expectedContentLength<0)
            if let http=response as? HTTPURLResponse,http.statusCode==200,png,
               response.expectedContentLength<=TerrariumPNG.maxBytes {completionHandler(.allow)}
            else {
                lock.lock();transfers[dataTask.taskIdentifier]?.failure=MapzenTerrain.Issue.response((response as? HTTPURLResponse)?.statusCode ?? -1,response.mimeType ?? "-",response.expectedContentLength);lock.unlock()
                completionHandler(.cancel)
            }
        }
        func urlSession(_ session:URLSession,dataTask:URLSessionDataTask,didReceive data:Data) {
            let id=dataTask.taskIdentifier
            lock.lock()
            guard let size=transfers[id]?.body.count,transfers[id]?.failure==nil else {lock.unlock();return}
            if data.count>TerrariumPNG.maxBytes-size {
                transfers[id]?.failure=MapzenTerrain.Issue.tooLarge;lock.unlock();dataTask.cancel()
            } else {transfers[id]?.body.append(data);lock.unlock()}
        }
        func urlSession(_ session:URLSession,task:URLSessionTask,didCompleteWithError error:Error?) {
            lock.lock();let transfer=transfers.removeValue(forKey:task.taskIdentifier);lock.unlock()
            guard let transfer else {return}
            if let failure=transfer.failure ?? error {transfer.continuation.resume(throwing:failure)}
            else {transfer.continuation.resume(returning:transfer.body)}
        }
    }
}
