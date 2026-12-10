///|
/// Shared main-queue `NSURLSession` for Apple P3 zero-GIL HTTP and WebSocket
/// completions. Using `delegate_queue=NSOperationQueue::main_queue()` ensures
/// all completion handlers execute directly on the main thread without
/// acquiring `objc2_gil` on a background GCD delegate queue.
///
/// IMPORTANT: Callers MUST NOT synchronously block the main thread (e.g. via
/// `dispatch_semaphore_wait` or a nested blocking wait) waiting for a
/// completion handler from this session — doing so will deadlock because the
/// completion itself is queued on `NSOperationQueue.mainQueue`.

///|
let cached_main_url_session : Ref[@Foundation.NSURLSession?] = { val: None, }

///|
pub fn main_queue_url_session() -> @Foundation.NSURLSession {
  match cached_main_url_session.val {
    Some(s) => s
    None => {
      let cfg = @Foundation.NSURLSessionConfiguration::default_session_configuration()
      let s = @Foundation.NSURLSession::session_with_configuration_delegate(
        cfg,
        delegate_queue=@Foundation.NSOperationQueue::main_queue(),
      )
      cached_main_url_session.val = Some(s)
      s
    }
  }
}

///|
/// Open a WebSocket task on `main_queue_url_session()` and resume it so
/// `receive_message` completions fire directly on the main thread.
pub fn connect_websocket_main_queue(
  url : String,
) -> @Foundation.NSURLSessionWebSocketTask? {
  match @Foundation.NSURL::url_with_string(url) {
    None => None
    Some(ns_url) => {
      let scheme = ns_url.scheme().unwrap_or("").to_lower()
      if scheme != "ws" && scheme != "wss" {
        return None
      }
      let task = main_queue_url_session().web_socket_task_with_url(ns_url)
      task.as_nsurlsessiontask().resume_()
      Some(task)
    }
  }
}

///|
/// Non-blocking GET on `main_queue_url_session()`; `on_done` runs on the
/// main thread.
pub fn fetch_url_bytes_async(
  url_str : String,
  on_done : (Result[Bytes, String]) -> Unit,
  timeout_s~ : Double = 2.0,
) -> Unit {
  let nsurl = match @Foundation.NSURL::url_with_string(url_str) {
    Some(u) => u
    None => {
      on_done(Err("invalid URL: \{url_str}"))
      return
    }
  }
  let req = @Foundation.NSMutableURLRequest::request_with_url(nsurl)
  req.set_http_method("GET")
  req.set_timeout_interval(timeout_s)
  let task = main_queue_url_session().data_task_with_request_completion_handler(
    req.as_nsurlrequest(),
    fn(data_opt, resp_opt, err_opt) {
      let status = match resp_opt {
        Some(resp) => {
          let obj = resp.as_object()
          if @Foundation.NSObject::from_object(obj).is_kind_of_class(
              @Foundation.NSHTTPURLResponse::class(),
            ) {
            @Foundation.NSHTTPURLResponse::from_object(obj).status_code()
          } else {
            0L
          }
        }
        None => 0L
      }
      match err_opt {
        Some(err) => on_done(Err(err.to_string()))
        None if status >= 400L => on_done(Err("HTTP \{status} for \{url_str}"))
        None =>
          match data_opt {
            Some(d) => on_done(Ok(d.to_bytes()))
            None => on_done(Err("empty response"))
          }
      }
    },
  )
  task.as_nsurlsessiontask().resume_()
}
