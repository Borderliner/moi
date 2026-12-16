#import <Foundation/Foundation.h>
#include "modules/network/network.h"

// URLSession delivers callbacks on its serial delegate queue. Never capture
// Transport or Scheme buffers there. A timed-out worker may return before
// cancellation has finished, including during TLS and WebSocket upgrades.
@interface MoiClient : NSObject <NSURLSessionDataDelegate, NSURLSessionWebSocketDelegate>
@property(nonatomic, strong) NSURLSession *session;
@property(nonatomic, strong) NSURLSessionWebSocketTask *socket;
@property(nonatomic, strong) NSMutableData *body;
@property(nonatomic, strong) NSData *headers;
@property(nonatomic, copy) NSString *failure;
@property(nonatomic, strong) dispatch_semaphore_t ready;
@property(nonatomic) NSInteger status;
@property(nonatomic) NSUInteger limit;
@property(nonatomic) BOOL finished;
@property(atomic) BOOL closed;
@end

@implementation MoiClient
- (void)finish:(NSString *)failure {
    if (self.finished) return;
    self.failure = failure;
    self.finished = YES;
    dispatch_semaphore_signal(self.ready);
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
    willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request
    completionHandler:(void (^)(NSURLRequest *))completionHandler {
    completionHandler(nil);
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task
    didReceiveResponse:(NSURLResponse *)response
    completionHandler:(void (^)(NSURLSessionResponseDisposition))completionHandler {
    if (![response isKindOfClass:NSHTTPURLResponse.class]) {
        [self finish:@"invalid HTTP response"];
        completionHandler(NSURLSessionResponseCancel);
        return;
    }
    NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
    NSDictionary *fields = http.allHeaderFields;
    NSMutableData *headers = [NSMutableData data];
    for (NSString *name in fields) {
        NSString *line = [NSString stringWithFormat:@"%@: %@\r\n", name, fields[name]];
        NSData *bytes = [line dataUsingEncoding:NSUTF8StringEncoding];
        if (!bytes || bytes.length > 256 * 1024 - headers.length) {
            [self finish:@"response headers too large"];
            completionHandler(NSURLSessionResponseCancel);
            return;
        }
        [headers appendData:bytes];
    }
    self.status = http.statusCode;
    self.headers = headers;
    completionHandler(NSURLSessionResponseAllow);
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveData:(NSData *)data {
    if (self.finished) return;
    if (data.length > self.limit - self.body.length) {
        [self finish:@"response too large"];
        [task cancel];
    } else {
        [self.body appendData:data];
    }
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    if (!self.finished)
        [self finish:error ? error.localizedDescription : self.status ? nil : @"missing response"];
}

- (void)URLSession:(NSURLSession *)session webSocketTask:(NSURLSessionWebSocketTask *)task
    didOpenWithProtocol:(NSString *)protocol {
    self.status = 101;
    [self finish:nil];
}

- (void)URLSession:(NSURLSession *)session webSocketTask:(NSURLSessionWebSocketTask *)task
    didCloseWithCode:(NSURLSessionWebSocketCloseCode)code reason:(NSData *)reason {
    self.closed = YES;
}
@end

static BOOL waitFor(dispatch_semaphore_t done, int ms) {
    return dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, (int64_t)ms * NSEC_PER_MSEC)) == 0;
}

static BOOL copyData(NSData *bytes, unsigned char **dest, int *size) {
    free(*dest);
    *size = (int)bytes.length;
    *dest = *size ? malloc(bytes.length) : NULL;
    if (!*size) return YES;
    if (!*dest) return NO;
    memcpy(*dest, bytes.bytes, bytes.length);
    return YES;
}

int moi_net_execute(Transport *t) {
    @autoreleasepool {
        BOOL ws = !strcmp(t->method, "WEBSOCKET");
        NSString *url = [NSString stringWithUTF8String:t->url];
        // Scheme validates both transports using http(s) scheme names.
        if (ws) url = [@"ws" stringByAppendingString:[url substringFromIndex:4]];
        NSURL *endpoint = [NSURL URLWithString:url];
        if (!endpoint.host.length) return moi_net_fail(t, "invalid URL");
        NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:endpoint];
        request.timeoutInterval = t->timeout / 1000.0;
        NSString *fields = [NSString stringWithUTF8String:t->fields];
        for (NSString *line in [fields componentsSeparatedByString:@"\r\n"]) {
            if (!line.length) continue;
            NSRange split = [line rangeOfString:@": "];
            if (split.location == NSNotFound) return moi_net_fail(t, "invalid header");
            [request addValue:[line substringFromIndex:NSMaxRange(split)]
           forHTTPHeaderField:[line substringToIndex:split.location]];
        }
        NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
        config.HTTPCookieStorage = nil;
        config.HTTPShouldSetCookies = NO;
        config.URLCredentialStorage = nil;
        config.URLCache = nil;
        MoiClient *client = [MoiClient new];
        client.ready = dispatch_semaphore_create(0);
        client.limit = t->limit;
        client.session = [NSURLSession sessionWithConfiguration:config delegate:client delegateQueue:nil];
        t->state = (__bridge_retained void *)client;
        if (ws) {
            client.socket = [client.session webSocketTaskWithRequest:request];
            client.socket.maximumMessageSize = t->limit;
            [client.socket resume];
        } else {
            request.HTTPMethod = [NSString stringWithUTF8String:t->method];
            if (t->length) request.HTTPBody = [NSData dataWithBytes:t->input length:t->length];
            client.body = [NSMutableData data];
            [[client.session dataTaskWithRequest:request] resume];
        }
        if (!waitFor(client.ready, t->timeout)) return moi_net_fail(t, "network timeout");
        if (client.failure) return moi_net_fail(t, client.failure.UTF8String);
        if (!ws && (!copyData(client.body, &t->output, &t->size) ||
                    !copyData(client.headers, &t->headers, &t->header_size)))
            return moi_net_fail(t, "cannot allocate response");
        return (int)client.status;
    }
}

int moi_net_send(Transport *t, int text) {
    @autoreleasepool {
        MoiClient *client = (__bridge MoiClient *)t->state;
        NSData *bytes = t->length ? [NSData dataWithBytes:t->input length:t->length] : NSData.data;
        NSURLSessionWebSocketMessage *value;
        if (text) {
            NSString *string = [[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding];
            if (!string) return moi_net_fail(t, "invalid UTF-8 message");
            value = [[NSURLSessionWebSocketMessage alloc] initWithString:string];
        } else value = [[NSURLSessionWebSocketMessage alloc] initWithData:bytes];
        dispatch_semaphore_t ready = dispatch_semaphore_create(0);
        __block NSError *error;
        [client.socket sendMessage:value completionHandler:^(NSError *failure) {
            error = failure;
            dispatch_semaphore_signal(ready);
        }];
        if (!waitFor(ready, t->timeout)) return moi_net_fail(t, "WebSocket send timeout");
        return error ? moi_net_fail(t, error.localizedDescription.UTF8String) : 0;
    }
}

int moi_net_receive(Transport *t) {
    @autoreleasepool {
        MoiClient *client = (__bridge MoiClient *)t->state;
        dispatch_semaphore_t ready = dispatch_semaphore_create(0);
        __block NSURLSessionWebSocketMessage *message;
        __block NSError *error;
        [client.socket receiveMessageWithCompletionHandler:^(NSURLSessionWebSocketMessage *value, NSError *failure) {
            message = value;
            error = failure;
            dispatch_semaphore_signal(ready);
        }];
        if (!waitFor(ready, t->timeout)) return moi_net_fail(t, "WebSocket receive timeout");
        if (!message) {
            NSURLSessionWebSocketCloseCode code = client.socket.closeCode;
            if (code == NSURLSessionWebSocketCloseCodeMessageTooBig)
                return moi_net_fail(t, "WebSocket message too large");
            if (client.closed || code == NSURLSessionWebSocketCloseCodeNormalClosure ||
                code == NSURLSessionWebSocketCloseCodeGoingAway) return 0;
            return moi_net_fail(t, error ? error.localizedDescription.UTF8String : "WebSocket receive failed");
        }
        BOOL text = message.type == NSURLSessionWebSocketMessageTypeString;
        NSData *bytes = text ? [message.string dataUsingEncoding:NSUTF8StringEncoding] : message.data;
        if (!bytes || bytes.length > t->limit) return moi_net_fail(t, "invalid WebSocket message");
        if (!copyData(bytes, &t->output, &t->size)) return moi_net_fail(t, "cannot allocate message");
        return text ? 1 : 2;
    }
}

void moi_net_close(Transport *t) {
    @autoreleasepool {
        MoiClient *client = (__bridge_transfer MoiClient *)t->state;
        t->state = NULL;
        [client.socket cancelWithCloseCode:NSURLSessionWebSocketCloseCodeNormalClosure reason:nil];
        [client.session invalidateAndCancel];
    }
}
