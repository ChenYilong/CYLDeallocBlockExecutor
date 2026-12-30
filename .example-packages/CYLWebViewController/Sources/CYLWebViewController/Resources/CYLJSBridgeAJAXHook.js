(function (global, factory) {
  typeof exports === 'object' && typeof module !== 'undefined' ? module.exports = factory() :
  typeof define === 'function' && define.amd ? define('lib/fetch.js', factory) :
  (global = typeof globalThis !== 'undefined' ? globalThis : global || self, global.CYLJSBridge = factory());
})(this, (function () { 'use strict';

  var support = {
    searchParams: 'URLSearchParams' in self,
    iterable: 'Symbol' in self && 'iterator' in Symbol,
    blob:
      'FileReader' in self &&
      'Blob' in self &&
      (function() {
        try {
          new Blob();
          return true
        } catch (e) {
          return false
        }
      })(),
    formData: 'FormData' in self,
    arrayBuffer: 'ArrayBuffer' in self
  };

  function isDataView(obj) {
    return obj && DataView.prototype.isPrototypeOf(obj)
  }

  if (support.arrayBuffer) {
    var viewClasses = [
      '[object Int8Array]',
      '[object Uint8Array]',
      '[object Uint8ClampedArray]',
      '[object Int16Array]',
      '[object Uint16Array]',
      '[object Int32Array]',
      '[object Uint32Array]',
      '[object Float32Array]',
      '[object Float64Array]'
    ];

    var isArrayBufferView =
      ArrayBuffer.isView ||
      function(obj) {
        return obj && viewClasses.indexOf(Object.prototype.toString.call(obj)) > -1
      };
  }

  function normalizeName(name) {
    if (typeof name !== 'string') {
      name = String(name);
    }
    if (/[^a-z0-9\-#$%&'*+.^_`|~!]/i.test(name) || name === '') {
      throw new TypeError('Invalid character in header field name')
    }
    return name.toLowerCase()
  }

  function normalizeValue(value) {
    if (typeof value !== 'string') {
      value = String(value);
    }
    return value
  }

  // Build a destructive iterator for the value list
  function iteratorFor(items) {
    var iterator = {
      next: function() {
        var value = items.shift();
        return {done: value === undefined, value: value}
      }
    };

    if (support.iterable) {
      iterator[Symbol.iterator] = function() {
        return iterator
      };
    }

    return iterator
  }

  function Headers(headers) {
    this.map = {};

    if (headers instanceof Headers) {
      headers.forEach(function(value, name) {
        this.append(name, value);
      }, this);
    } else if (Array.isArray(headers)) {
      headers.forEach(function(header) {
        this.append(header[0], header[1]);
      }, this);
    } else if (headers) {
      Object.getOwnPropertyNames(headers).forEach(function(name) {
        this.append(name, headers[name]);
      }, this);
    }
  }

  Headers.prototype.append = function(name, value) {
    name = normalizeName(name);
    value = normalizeValue(value);
    var oldValue = this.map[name];
    this.map[name] = oldValue ? oldValue + ', ' + value : value;
  };

  Headers.prototype['delete'] = function(name) {
    delete this.map[normalizeName(name)];
  };

  Headers.prototype.get = function(name) {
    name = normalizeName(name);
    return this.has(name) ? this.map[name] : null
  };

  Headers.prototype.has = function(name) {
    return this.map.hasOwnProperty(normalizeName(name))
  };

  Headers.prototype.set = function(name, value) {
    this.map[normalizeName(name)] = normalizeValue(value);
  };

  Headers.prototype.forEach = function(callback, thisArg) {
    for (var name in this.map) {
      if (this.map.hasOwnProperty(name)) {
        callback.call(thisArg, this.map[name], name, this);
      }
    }
  };

  Headers.prototype.keys = function() {
    var items = [];
    this.forEach(function(value, name) {
      items.push(name);
    });
    return iteratorFor(items)
  };

  Headers.prototype.values = function() {
    var items = [];
    this.forEach(function(value) {
      items.push(value);
    });
    return iteratorFor(items)
  };

  Headers.prototype.entries = function() {
    var items = [];
    this.forEach(function(value, name) {
      items.push([name, value]);
    });
    return iteratorFor(items)
  };

  if (support.iterable) {
    Headers.prototype[Symbol.iterator] = Headers.prototype.entries;
  }

  function consumed(body) {
    if (body.bodyUsed) {
      return Promise.reject(new TypeError('Already read'))
    }
    body.bodyUsed = true;
  }

  function fileReaderReady(reader) {
    return new Promise(function(resolve, reject) {
      reader.onload = function() {
        resolve(reader.result);
      };
      reader.onerror = function() {
        reject(reader.error);
      };
    })
  }

  function readBlobAsArrayBuffer(blob) {
    var reader = new FileReader();
    var promise = fileReaderReady(reader);
    reader.readAsArrayBuffer(blob);
    return promise
  }

  function readBlobAsText(blob) {
    var reader = new FileReader();
    var promise = fileReaderReady(reader);
    reader.readAsText(blob);
    return promise
  }

  function readArrayBufferAsText(buf) {
    var view = new Uint8Array(buf);
    var chars = new Array(view.length);

    for (var i = 0; i < view.length; i++) {
      chars[i] = String.fromCharCode(view[i]);
    }
    return chars.join('')
  }

  function bufferClone(buf) {
    if (buf.slice) {
      return buf.slice(0)
    } else {
      var view = new Uint8Array(buf.byteLength);
      view.set(new Uint8Array(buf));
      return view.buffer
    }
  }

  function Body() {
    this.bodyUsed = false;

    this._initBody = function(body) {
      /*
        fetch-mock wraps the Response object in an ES6 Proxy to
        provide useful test harness features such as flush. However, on
        ES5 browsers without fetch or Proxy support pollyfills must be used;
        the proxy-pollyfill is unable to proxy an attribute unless it exists
        on the object before the Proxy is created. This change ensures
        Response.bodyUsed exists on the instance, while maintaining the
        semantic of setting Request.bodyUsed in the constructor before
        _initBody is called.
      */
      this.bodyUsed = this.bodyUsed;
      this._bodyInit = body;
      if (!body) {
        this._bodyText = '';
      } else if (typeof body === 'string') {
        this._bodyText = body;
      } else if (support.blob && Blob.prototype.isPrototypeOf(body)) {
        this._bodyBlob = body;
      } else if (support.formData && FormData.prototype.isPrototypeOf(body)) {
        this._bodyFormData = body;
      } else if (support.searchParams && URLSearchParams.prototype.isPrototypeOf(body)) {
        this._bodyText = body.toString();
      } else if (support.arrayBuffer && support.blob && isDataView(body)) {
        this._bodyArrayBuffer = bufferClone(body.buffer);
        // IE 10-11 can't handle a DataView body.
        this._bodyInit = new Blob([this._bodyArrayBuffer]);
      } else if (support.arrayBuffer && (ArrayBuffer.prototype.isPrototypeOf(body) || isArrayBufferView(body))) {
        this._bodyArrayBuffer = bufferClone(body);
      } else {
        this._bodyText = body = Object.prototype.toString.call(body);
      }

      if (!this.headers.get('content-type')) {
        if (typeof body === 'string') {
          this.headers.set('content-type', 'text/plain;charset=UTF-8');
        } else if (this._bodyBlob && this._bodyBlob.type) {
          this.headers.set('content-type', this._bodyBlob.type);
        } else if (support.searchParams && URLSearchParams.prototype.isPrototypeOf(body)) {
          this.headers.set('content-type', 'application/x-www-form-urlencoded;charset=UTF-8');
        }
      }
    };

    if (support.blob) {
      this.blob = function() {
        var rejected = consumed(this);
        if (rejected) {
          return rejected
        }

        if (this._bodyBlob) {
          return Promise.resolve(this._bodyBlob)
        } else if (this._bodyArrayBuffer) {
          return Promise.resolve(new Blob([this._bodyArrayBuffer]))
        } else if (this._bodyFormData) {
          throw new Error('could not read FormData body as blob')
        } else {
          return Promise.resolve(new Blob([this._bodyText]))
        }
      };

      this.arrayBuffer = function() {
        if (this._bodyArrayBuffer) {
          return consumed(this) || Promise.resolve(this._bodyArrayBuffer)
        } else {
          return this.blob().then(readBlobAsArrayBuffer)
        }
      };
    }

    this.text = function() {
      var rejected = consumed(this);
      if (rejected) {
        return rejected
      }

      if (this._bodyBlob) {
        return readBlobAsText(this._bodyBlob)
      } else if (this._bodyArrayBuffer) {
        return Promise.resolve(readArrayBufferAsText(this._bodyArrayBuffer))
      } else if (this._bodyFormData) {
        throw new Error('could not read FormData body as text')
      } else {
        return Promise.resolve(this._bodyText)
      }
    };

    if (support.formData) {
      this.formData = function() {
        return this.text().then(decode)
      };
    }

    this.json = function() {
      return this.text().then(JSON.parse)
    };

    return this
  }

  // HTTP methods whose capitalization should be normalized
  var methods = ['DELETE', 'GET', 'HEAD', 'OPTIONS', 'POST', 'PUT'];

  function normalizeMethod(method) {
    var upcased = method.toUpperCase();
    return methods.indexOf(upcased) > -1 ? upcased : method
  }

  function Request(input, options) {
    options = options || {};
    var body = options.body;

    if (input instanceof Request) {
      if (input.bodyUsed) {
        throw new TypeError('Already read')
      }
      this.url = input.url;
      this.credentials = input.credentials;
      if (!options.headers) {
        this.headers = new Headers(input.headers);
      }
      this.method = input.method;
      this.mode = input.mode;
      this.signal = input.signal;
      if (!body && input._bodyInit != null) {
        body = input._bodyInit;
        input.bodyUsed = true;
      }
    } else {
      this.url = String(input);
    }

    this.credentials = options.credentials || this.credentials || 'same-origin';
    if (options.headers || !this.headers) {
      this.headers = new Headers(options.headers);
    }
    this.method = normalizeMethod(options.method || this.method || 'GET');
    this.mode = options.mode || this.mode || null;
    this.signal = options.signal || this.signal;
    this.referrer = null;

    if ((this.method === 'GET' || this.method === 'HEAD') && body) {
      throw new TypeError('Body not allowed for GET or HEAD requests')
    }
    this._initBody(body);
  }

  Request.prototype.clone = function() {
    return new Request(this, {body: this._bodyInit})
  };

  function decode(body) {
    var form = new FormData();
    body
      .trim()
      .split('&')
      .forEach(function(bytes) {
        if (bytes) {
          var split = bytes.split('=');
          var name = split.shift().replace(/\+/g, ' ');
          var value = split.join('=').replace(/\+/g, ' ');
          form.append(decodeURIComponent(name), decodeURIComponent(value));
        }
      });
    return form
  }

  function parseHeaders(rawHeaders) {
    var headers = new Headers();
    // Replace instances of \r\n and \n followed by at least one space or horizontal tab with a space
    // https://tools.ietf.org/html/rfc7230#section-3.2
    var preProcessedHeaders = rawHeaders.replace(/\r?\n[\t ]+/g, ' ');
    preProcessedHeaders.split(/\r?\n/).forEach(function(line) {
      var parts = line.split(':');
      var key = parts.shift().trim();
      if (key) {
        var value = parts.join(':').trim();
        headers.append(key, value);
      }
    });
    return headers
  }

  Body.call(Request.prototype);

  function Response(bodyInit, options) {
    if (!options) {
      options = {};
    }

    this.type = 'default';
    this.status = options.status === undefined ? 200 : options.status;
    this.ok = this.status >= 200 && this.status < 300;
    this.statusText = 'statusText' in options ? options.statusText : '';
    this.headers = new Headers(options.headers);
    this.url = options.url || '';
    this._initBody(bodyInit);
  }

  Body.call(Response.prototype);

  Response.prototype.clone = function() {
    return new Response(this._bodyInit, {
      status: this.status,
      statusText: this.statusText,
      headers: new Headers(this.headers),
      url: this.url
    })
  };

  Response.error = function() {
    var response = new Response(null, {status: 0, statusText: ''});
    response.type = 'error';
    return response
  };

  var redirectStatuses = [301, 302, 303, 307, 308];

  Response.redirect = function(url, status) {
    if (redirectStatuses.indexOf(status) === -1) {
      throw new RangeError('Invalid status code')
    }

    return new Response(null, {status: status, headers: {location: url}})
  };

  var DOMException = self.DOMException;
  try {
    new DOMException();
  } catch (err) {
    DOMException = function(message, name) {
      this.message = message;
      this.name = name;
      var error = Error(message);
      this.stack = error.stack;
    };
    DOMException.prototype = Object.create(Error.prototype);
    DOMException.prototype.constructor = DOMException;
  }

  function fetch(input, init) {
    return new Promise(function(resolve, reject) {
      var request = new Request(input, init);

      if (request.signal && request.signal.aborted) {
        return reject(new DOMException('Aborted', 'AbortError'))
      }

      var xhr = new XMLHttpRequest();

      function abortXhr() {
        xhr.abort();
      }

      xhr.onload = function() {
        var options = {
          status: xhr.status,
          statusText: xhr.statusText,
          headers: parseHeaders(xhr.getAllResponseHeaders() || '')
        };
        options.url = 'responseURL' in xhr ? xhr.responseURL : options.headers.get('X-Request-URL');
        var body = 'response' in xhr ? xhr.response : xhr.responseText;
        setTimeout(function() {
          resolve(new Response(body, options));
        }, 0);
      };

      xhr.onerror = function() {
        setTimeout(function() {
          reject(new TypeError('Network request failed'));
        }, 0);
      };

      xhr.ontimeout = function() {
        setTimeout(function() {
          reject(new TypeError('Network request failed'));
        }, 0);
      };

      xhr.onabort = function() {
        setTimeout(function() {
          reject(new DOMException('Aborted', 'AbortError'));
        }, 0);
      };

      function fixUrl(url) {
        try {
          return url === '' && self.location.href ? self.location.href : url
        } catch (e) {
          return url
        }
      }

      xhr.open(request.method, fixUrl(request.url), true);

      if (request.credentials === 'include') {
        xhr.withCredentials = true;
      } else if (request.credentials === 'omit') {
        xhr.withCredentials = false;
      }

      if ('responseType' in xhr) {
        if (support.blob) {
          xhr.responseType = 'blob';
        } else if (
          support.arrayBuffer &&
          request.headers.get('Content-Type').indexOf('application/octet-stream') !== -1
        ) {
          xhr.responseType = 'arraybuffer';
        }
      }

      request.headers.forEach(function(value, name) {
        xhr.setRequestHeader(name, value);
      });

      if (request.signal) {
        request.signal.addEventListener('abort', abortXhr);

        xhr.onreadystatechange = function() {
          // DONE (success or failure)
          if (xhr.readyState === 4) {
            request.signal.removeEventListener('abort', abortXhr);
          }
        };
      }

      xhr.send(typeof request._bodyInit === 'undefined' ? null : request._bodyInit);
    })
  }

  fetch.polyfill = true;

  // 先备份
  var originHeaders = self.Headers;
  var originRequest = self.Request;
  var originResponse = self.Response;
  var originFetch = self.fetch;

  if (!self.fetch) {
    self.fetch = fetch;
    self.Headers = Headers;
    self.Request = Request;
    self.Response = Response;
  }

  function enableFetchHook(enable) {
    if (originFetch) { // 如果当前系统支持 fetch，才需要 hook
      if (enable) {
        // 开启 fetch hook
        self.fetch = fetch;
        self.Headers = Headers;
        self.Request = Request;
        self.Response = Response;
      } else {
        // 关闭 fetch hook
        self.fetch = originFetch;
        self.Headers = originHeaders;
        self.Request = originRequest;
        self.Response = originResponse;
      }
    }
  }

  /******************************************************************************
  Copyright (c) Microsoft Corporation.

  Permission to use, copy, modify, and/or distribute this software for any
  purpose with or without fee is hereby granted.

  THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES WITH
  REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED WARRANTIES OF MERCHANTABILITY
  AND FITNESS. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR ANY SPECIAL, DIRECT,
  INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES WHATSOEVER RESULTING FROM
  LOSS OF USE, DATA OR PROFITS, WHETHER IN AN ACTION OF CONTRACT, NEGLIGENCE OR
  OTHER TORTIOUS ACTION, ARISING OUT OF OR IN CONNECTION WITH THE USE OR
  PERFORMANCE OF THIS SOFTWARE.
  ***************************************************************************** */

  function __values(o) {
      var s = typeof Symbol === "function" && Symbol.iterator, m = s && o[s], i = 0;
      if (m) return m.call(o);
      if (o && typeof o.length === "number") return {
          next: function () {
              if (o && i >= o.length) o = void 0;
              return { value: o && o[i++], done: !o };
          }
      };
      throw new TypeError(s ? "Object is not iterable." : "Symbol.iterator is not defined.");
  }

  typeof SuppressedError === "function" ? SuppressedError : function (error, suppressed, message) {
      var e = new Error(message);
      return e.name = "SuppressedError", e.error = error, e.suppressed = suppressed, e;
  };

  var _CYLJSBridgeFormData = /** @class */ (function () {
      function _CYLJSBridgeFormData() {
      }
      /**
       * Hook FormData，由于低版本的 FormData 没有支持 entries() 等遍历 api，所以只是在 ajax send 里遍历，是无法获取到具体的值的，
       * 所以针对低版本的 iOS 系统做 Hook FormData 处理。
       */
      _CYLJSBridgeFormData.setupHook = function () {
          var originAppend = window.FormData.prototype['append'];
          var originEntries = window.FormData.prototype['entries'];
          if (!originEntries) {
              window.FormData.prototype['append'] = function () {
                  if (!this._entries) {
                      this._entries = [];
                  }
                  this._entries.push(arguments);
                  return originAppend.apply(this, arguments);
              };
          }
      };
      /**
       * 遍历表单记录
       */
      _CYLJSBridgeFormData.traversalEntries = function (formData, traversal) {
          var e_1, _a;
          if (formData._entries) { // 低版本的 iOS 系统，并不支持 entries() 方法，所以这里做兼容处理
              for (var i = 0; i < formData._entries.length; i++) {
                  var pair = formData._entries[i];
                  var key = pair[0];
                  var value = pair[1];
                  var fileName = pair.length > 2 ? pair[2] : null;
                  if (traversal) {
                      traversal(key, value, fileName);
                  }
              }
          }
          else {
              try {
                  // JS 里 FormData 表单实际上也是一个键值对
                  for (var _b = __values(formData.entries()), _c = _b.next(); !_c.done; _c = _b.next()) {
                      var pair = _c.value;
                      var key = pair[0];
                      var value = pair[1];
                      if (traversal) {
                          traversal(key, value, null);
                      }
                  }
              }
              catch (e_1_1) { e_1 = { error: e_1_1 }; }
              finally {
                  try {
                      if (_c && !_c.done && (_a = _b.return)) _a.call(_b);
                  }
                  finally { if (e_1) throw e_1.error; }
              }
          }
      };
      return _CYLJSBridgeFormData;
  }());

  /// <reference path="../../types/index.d.ts" />
  /**
   * CYLJSBridge 工具
   */
  var CYLJSBridgeUtil = /** @class */ (function () {
      function CYLJSBridgeUtil() {
      }
      /**
       * FIX: issue #82
       * [EN] A typed array or DataView body (reCAPTCHA sends a Uint8Array) is binary too: copy the bytes it shows.
       * [CN] 类型化数组或 DataView 的 body（reCAPTCHA 发送 Uint8Array）同样是二进制：复制它所表示的字节。
       */
      CYLJSBridgeUtil.convertArrayBufferViewToArrayBuffer = function (view) {
          return view.buffer.slice(view.byteOffset, view.byteOffset + view.byteLength);
      };
      /**
       * 把 arraybuffer 转成 base64
       * @param arraybuffer
       */
      CYLJSBridgeUtil.convertArrayBufferToBase64 = function (arraybuffer) {
          var uint8Array = new Uint8Array(arraybuffer);
          var charCode = "";
          var length = uint8Array.byteLength;
          for (var i = 0; i < length; i++) {
              charCode += String.fromCharCode(uint8Array[i]);
          }
          // 字符串转成base64
          return window.btoa(charCode);
      };
      /**
       * 转换 form 表单到 json 对象
       * @param formData
       * @param callback
       */
      CYLJSBridgeUtil.convertFormDataToJson = function (formData, callback, onError) {
          var allPromise = [];
          _CYLJSBridgeFormData.traversalEntries(formData, function (key, value, fileName) {
              allPromise.push(CYLJSBridgeUtil.convertSingleFormDataRecordToArray(key, value, fileName));
          });
          Promise.all(allPromise).then(function (formDatas) {
              var formDataJson = {};
              var formDataFileKeys = [];
              for (var i = 0; i < formDatas.length; i++) {
                  var singleKeyValue = formDatas[i];
                  // 只要不是字符串，那就是一个类文件对象，需要加入到 formDataFileKeys 里，方便 native 做编码转换
                  if (singleKeyValue.length > 1 && !(typeof singleKeyValue[1] == "string")) {
                      formDataFileKeys.push(singleKeyValue[0]);
                  }
              }
              formDataJson['fileKeys'] = formDataFileKeys;
              formDataJson['formData'] = formDatas;
              callback(formDataJson);
          }).catch(function (error) {
              console.log(error);
              // [EN] The caller has already taken the submission over; let it fall back instead of sending nothing.
              // [CN] 调用方已经接管了本次提交；让它回退到原始发送，而不是什么都不发。
              if (onError) {
                  onError(error);
              }
          });
      };
      /**
       * 转换表单单条记录到一个数组对象
       * @param key
       * @param value
       * @param fileName
       */
      CYLJSBridgeUtil.convertSingleFormDataRecordToArray = function (key, value, fileName) {
          return new Promise(function (resolve, reject) {
              var singleKeyValue = [];
              singleKeyValue.push(key);
              if (value instanceof File || value instanceof Blob) { // 针对文件特殊处理
                  var reader = new FileReader();
                  reader.readAsDataURL(value);
                  reader.onload = function (ev) {
                      var base64 = ev.target.result;
                      var formDataFile = {
                          name: fileName ? fileName : (value instanceof File ? value.name : ''),
                          lastModified: value instanceof File ? value.lastModified : 0,
                          size: value.size,
                          type: value.type,
                          data: base64
                      };
                      singleKeyValue.push(formDataFile);
                      resolve(singleKeyValue);
                      return null;
                  };
                  reader.onerror = function (ev) {
                      reject(Error("formdata 表单读取文件数据失败"));
                      return null;
                  };
              }
              else {
                  singleKeyValue.push(value);
                  resolve(singleKeyValue);
              }
          });
      };
      /**
       * 读取单个文件数据，并转成 base64，最后返回 json 对象
       * @param file
       */
      CYLJSBridgeUtil.convertFileToJson = function (file) {
          return new Promise(function (resolve, reject) {
              var reader = new FileReader();
              reader.readAsDataURL(file);
              reader.onload = function (ev) {
                  var base64 = ev.target.result;
                  var formDataFile = {
                      name: file instanceof File ? file.name : '',
                      lastModified: file instanceof File ? file.lastModified : 0,
                      size: file.size,
                      type: file.type,
                      data: base64
                  };
                  resolve(formDataFile);
                  return null;
              };
              reader.onerror = function (ev) {
                  reject(Error("formdata 表单读取文件数据失败"));
                  return null;
              };
          });
      };
      return CYLJSBridgeUtil;
  }());
  /**
   * 处理 iframe 相关
   */
  var CYLJSBridgeIframe = /** @class */ (function () {
      function CYLJSBridgeIframe() {
      }
      /**
       * 分发消息
       * @param messageString
       */
      CYLJSBridgeIframe.dispatchMessage = function (messageString) {
          // 处理有 iframe 的情况
          var iframes = document.querySelectorAll("iframe");
          if (iframes) {
              var len = iframes.length;
              for (var i = 0; i < len; i++) {
                  var win = iframes[i].contentWindow;
                  win.postMessage(messageString, '*');
              }
          }
      };
      /**
       * 添加消息监听处理
       */
      CYLJSBridgeIframe.addMessageListener = function () {
          // iframe 内处理来自父 window 的消息
          window.addEventListener('message', function (e) {
              var data = e.data;
              if (typeof data == "string") {
                  var str = data;
                  if (str.indexOf("messageType") != -1) {
                      window.CYLJSBridge._handleMessageFromNative(str);
                  }
              }
          });
      };
      /**
       * 添加 ajax 消息监听处理
       */
      CYLJSBridgeIframe.addAjaxMessageListener = function () {
          // iframe 内处理来自父 window ajax 回调消息
          window.addEventListener('message', function (e) {
              var data = e.data;
              if (typeof data == "string") {
                  var str = data;
                  if (str.indexOf("ajaxType") != -1) {
                      window._CYLJSBridgeXHR.setProperties(str);
                  }
              }
          });
      };
      /**
       * 让 iframe 能够注入 app 里面的脚本
       */
      CYLJSBridgeIframe.setupHook = function () {
          // 设置 iframe 标签 的 sandbox 属性
          document.addEventListener('DOMContentLoaded', function () {
              var iframes = document.querySelectorAll("iframe");
              if (iframes) {
                  var len = iframes.length;
                  for (var i = 0; i < len; i++) {
                      var iframe = iframes[i];
                      if (iframe.getAttribute('sandbox') && iframe.getAttribute('sandbox').indexOf('allow-scripts') == -1) {
                          iframe.setAttribute('sandbox', iframe.getAttribute('sandbox') + ' allow-scripts');
                      }
                  }
              }
          });
          // 设置 iframe 动态创建的 sandbox 属性
          var originalCreateElement = document.createElement;
          document.createElement = function (tag) {
              var element = originalCreateElement.call(document, tag);
              if (tag.toLowerCase() === 'iframe') {
                  try {
                      var iframeSandbox = Object.getOwnPropertyDescriptor(window.HTMLIFrameElement, 'sandbox') ||
                          Object.getOwnPropertyDescriptor(HTMLIFrameElement.prototype, 'sandbox');
                      if (iframeSandbox && iframeSandbox.configurable) {
                          Object.defineProperty(element, 'sandbox', {
                              configurable: true,
                              enumerable: true,
                              get: function () {
                                  return iframeSandbox.get.call(element);
                              },
                              set: function (val) {
                                  if (val.indexOf('allow-scripts') == -1) {
                                      val = val + ' allow-scripts';
                                  }
                                  iframeSandbox.set.call(element, val);
                              }
                          });
                      }
                  }
                  catch (e) {
                      console.log('this browser does not support reconfigure iframe sandbox property', e);
                  }
              }
              return element;
          };
      };
      return CYLJSBridgeIframe;
  }());

  /// <reference path="../../types/index.d.ts" />
  /**
   * 建立与 native 的数据通信
   */
  var CYLJSBridge = /** @class */ (function () {
      function CYLJSBridge() {
          // [CN] 每个 frame 从随机值开始，避免主页面与 iframe 的 callbackId 相同而互相消费回调（issue #79）。
          // [EN] Start each frame at a random value so the main page and its iframes never share a callbackId and
          // [EN] consume each other's callbacks (issue #79).
          this.uniqueId = Math.floor(Math.random() * 1000000) + 1;
          // [EN] A random prefix per frame plus the counter makes the id unique, not only unlikely to collide.
          // [CN] 每个 frame 的随机前缀加上计数器，使 id 唯一，而不仅仅是不太可能冲突。
          this.framePrefix = Math.random().toString(36).slice(2, 10);
          this.callbackCache = {};
          this.eventCallbackCache = {};
      }
      /**
       * 调用 Natvie 方法
       * @param module 模块
       * @param method 方法
       * @param data 数据
       * @param callback 调用回调
       */
      CYLJSBridge.prototype.callNative = function (module, method, data, callback) {
          var message = {
              module: module || 'default',
              method: method,
              data: data,
              callbackId: null
          };
          if (callback) {
              // 拼装 callbackId
              var callbackId = 'cb_' + message.module + '_' + method + '_' + this.framePrefix + '_' + (this.uniqueId++) + '_' + new Date().getTime();
              // 缓存 callback，用于在 Native 处理完消息后，通知 H5
              this.callbackCache[callbackId] = callback;
              // 追加 callbackId 属性
              message.callbackId = callbackId;
          }
          // 发送消息给 Native
          window.webkit.messageHandlers.CYLJSBridgeMessage.postMessage(message);
      };
      /**
       * 用于处理来自 Native 的消息
       * @param callbackMessage 回调消息
       */
      CYLJSBridge.prototype._handleMessageFromNative = function (messageString) {
          var callbackMessage = JSON.parse(messageString);
          if (callbackMessage.messageType === "callback" /* CYL.MessageType.Callback */) { // 回调消息
              var callback = this.callbackCache[callbackMessage.callbackId];
              if (callback) { // 执行 callback 回调，并删除缓存的 callback
                  callback(callbackMessage.data);
                  this.callbackCache[callbackMessage.callbackId] = null;
                  delete this.callbackCache[callbackMessage.callbackId];
              }
          }
          else if (callbackMessage.messageType === "event" /* CYL.MessageType.Event */) { // 事件消息
              // 支持批量事件调用
              var obsevers = this.eventCallbackCache[callbackMessage.eventName];
              if (obsevers) {
                  for (var i = 0; i < obsevers.length; i++) {
                      var eventCallback = obsevers[i];
                      if (eventCallback) {
                          eventCallback(callbackMessage.data);
                      }
                  }
              }
          }
          // 处理有 iframe 的情况
          CYLJSBridgeIframe.dispatchMessage(messageString);
      };
      /**
       * 异步调用方法
       * @param module 模块
       * @param method 方法
       * @param data 数据
       * @param callback 调用回调
       */
      CYLJSBridge.prototype.call = function (module, method, data, callback) {
          this.callNative(module, method, data, callback);
      };
      /**
       * 同步调用方法
       * @param module 模块
       * @param method 方法
       * @param data 数据
       */
      CYLJSBridge.prototype.syncCall = function (module, method, data) {
          function call() {
              var message = {
                  module: module || 'default',
                  method: method,
                  data: data,
              };
              var messageString = JSON.stringify(message);
              var response = window.prompt("CYLJSBridge", messageString);
              return response ? JSON.parse(response) : null;
          }
          try {
              return call();
          }
          catch (e) {
              // https://developer.mozilla.org/en-US/docs/Web/API/WindowEventHandlers/onbeforeunload
              console.log('window.prompt will happen error when beforeunload event triggered', e);
              return null;
          }
      };
      /**
       * 监听事件
       * @param eventName 事件名字
       * @param callback 事件回调
       */
      CYLJSBridge.prototype.on = function (eventName, callback) {
          // 使用数组，支持多个观察者
          var obsevers = this.eventCallbackCache[eventName];
          if (obsevers) {
              obsevers.push(callback);
          }
          else {
              obsevers = [callback];
              this.eventCallbackCache[eventName] = obsevers;
          }
      };
      /**
       * 取消监听事件
       * @param eventName 事件名字
       */
      CYLJSBridge.prototype.off = function (eventName) {
          var obsevers = this.eventCallbackCache[eventName];
          if (obsevers && obsevers.length > 0) {
              obsevers.splice(0, obsevers.length);
          }
      };
      return CYLJSBridge;
  }());

  /// <reference path="../../types/index.d.ts" />
  /**
   * hook document.cookie
   */
  var _CYLJSBridgeCOOKIE = /** @class */ (function () {
      function _CYLJSBridgeCOOKIE() {
      }
      _CYLJSBridgeCOOKIE.ready = function () {
          window.CYLJSBridge.call(_CYLJSBridgeCOOKIE.moduleName, 'bridgeReady', {});
      };
      // 静态属性和方法
      _CYLJSBridgeCOOKIE.moduleName = 'cookie';
      /**
       * 通过重新定义 cookie 属性来进行 cookie hook
       */
      _CYLJSBridgeCOOKIE.setupHook = function () {
          try {
              var cookieDesc = Object.getOwnPropertyDescriptor(Document.prototype, 'cookie') ||
                  Object.getOwnPropertyDescriptor(HTMLDocument.prototype, 'cookie');
              if (cookieDesc && cookieDesc.configurable) {
                  Object.defineProperty(document, 'cookie', {
                      configurable: true,
                      enumerable: true,
                      get: function () {
                          // console.log('getCookie');
                          // 当同时开启了 ajax hook 和 cookie get hook，才需要把 document.cookie 的读取通过同步 JSBridge 调用从 NSHTTPCookieStorage 中读取 cookie。
                          // 因为当非 ajax hook 情况下，说明是纯 WKWebView 的场景，那么 ajax 响应头里 Set-Cookie 只会存储在 WKCookie 里，所以此时是只能直接从 WKCookie 里读取 cookie 的。
                          if (window.CYLJSBridgeConfig.ajaxHook && window.CYLJSBridgeConfig.cookieGetHook) {
                              var cookieJson = window.CYLJSBridge.syncCall(_CYLJSBridgeCOOKIE.moduleName, 'cookie', {
                                  "url": window.location.href
                              });
                              return cookieJson.cookie;
                          }
                          return cookieDesc.get.call(document);
                      },
                      set: function (val) {
                          // console.log('setCookie');
                          if (window.CYLJSBridgeConfig.cookieSetHook) { // 如果开启 cookie set hook，则需要把 cookie 同步给 Native
                              window.CYLJSBridge.call(_CYLJSBridgeCOOKIE.moduleName, 'setCookie', {
                                  "cookie": val
                              });
                          }
                          cookieDesc.set.call(document, val);
                      }
                  });
              }
          }
          catch (e) {
              console.log('this browser does not support reconfigure document.cookie property', e);
          }
      };
      return _CYLJSBridgeCOOKIE;
  }());

  /// <reference path="../../types/index.d.ts" />
  // ===========================================================================
  // [EN] Part 1: the hook engine. It is the code of the folder `cyl-ajax-hook` (`src/xhr-hook.js`, `src/xhr-proxy.js`,
  //      `src/version.js`): ajax-hook 3.1.0 by wendux (https://github.com/wendux/Ajax-hook, MIT) with its open issues and
  //      pull requests applied. Kept as the folder has it, with no bridge code inside, so that the folder's own
  //      `test/unit.js` runs against this file (`node TS/test/ajax-hook-engine.test.js`). A change of the folder is
  //      brought over here; the bridge code is in part 2. The only differences from the folder: three `: any`
  //      annotations the TypeScript build needs.
  // [CN] 第一部分：hook 引擎。即 `cyl-ajax-hook` 文件夹的代码（`src/xhr-hook.js`、`src/xhr-proxy.js`、`src/version.js`）：
  //      wendux 的 ajax-hook 3.1.0（https://github.com/wendux/Ajax-hook，MIT），并应用了其未关闭的 issue 与 PR。
  //      保持与文件夹一致，内部不含桥接代码，因此文件夹自带的 `test/unit.js` 可直接对本文件运行
  //      （`node TS/test/ajax-hook-engine.test.js`）。文件夹有改动时同步到这里；桥接代码在第二部分。
  //      与文件夹的唯一差异：TypeScript 构建所需的三处 `: any` 标注。
  // ===========================================================================
  // ---- cyl-ajax-hook/src/version.js
  // Keep in sync with "version" in package.json (checked by test/unit.js).
  var version = '3.1.0';
  // ---- cyl-ajax-hook/src/xhr-hook.js
  var events = ['load', 'loadend', 'timeout', 'error', 'readystatechange', 'abort'];
  var OriginXhr = '__origin_xhr';
  // Standard attributes of XMLHttpRequest. `for...in` does not list them when the
  // page has already wrapped XMLHttpRequest with non-enumerable accessors
  // (see #98, #105), so they are checked by name as well.
  var standardAttrs = [
      'readyState', 'status', 'statusText', 'response', 'responseText', 'responseType',
      'responseURL', 'responseXML', 'timeout', 'upload', 'withCredentials',
      'onloadstart', 'onprogress'
  ];
  for (var n = 0; n < events.length; ++n)
      standardAttrs.push('on' + events[n]);
  function isEventHandlerName(attr) {
      return attr.substring(0, 2) === 'on';
  }
  function configEvent(event, xhrProxy) {
      var e = {};
      for (var attr in event)
          e[attr] = event[attr];
      // xhrProxy instead
      e.target = e.currentTarget = xhrProxy;
      return e;
  }
  function hook(proxy, win) {
      win = win || window;
      var originXhr = win.XMLHttpRequest;
      // `originXhr` is cleared by unHook, the hooked class still needs the real one.
      var RealXhr = originXhr;
      var hooking = true;
      var HookXMLHttpRequest = function () {
          // We shouldn't hookAjax XMLHttpRequest.prototype because we can't
          // guarantee that all attributes are on the prototype。
          // Instead, hooking XMLHttpRequest instance can avoid this problem.
          var xhr = new RealXhr();
          var that = this;
          var defined = Object.create(null);
          // Generate all callbacks(eg. onload) are enumerable (not undefined).
          for (var i = 0; i < events.length; ++i) {
              var key = 'on' + events[i];
              try {
                  if (xhr[key] === undefined)
                      xhr[key] = null;
              }
              catch (e) {
              }
          }
          function define(attr) {
              if (attr === OriginXhr || defined[attr])
                  return;
              defined[attr] = true;
              var type = "";
              try {
                  type = typeof xhr[attr]; // May cause exception on some browser
              }
              catch (e) {
              }
              // Event handlers are told apart by name: when the wrapped object already
              // holds a callback, `typeof` says "function" for them too (#130).
              if (type === "function" && !isEventHandlerName(attr)) {
                  // Methods of the prototype are inherited from the hooked prototype,
                  // so that a patch put on `XMLHttpRequest.prototype` later (monitoring
                  // libraries do so) is not shadowed by a copy on the instance.
                  if (prototypeMethods[attr])
                      return;
                  // hookAjax methods of xhr, such as `open`、`send` ...
                  // Defined, not assigned: an assignment may reach an accessor of the
                  // native prototype and throw "Illegal invocation" (#130).
                  Object.defineProperty(that, attr, {
                      value: hookFunction(attr),
                      writable: true,
                      enumerable: true,
                      configurable: true
                  });
              }
              else {
                  Object.defineProperty(that, attr, {
                      get: getterFactory(attr),
                      set: setterFactory(attr),
                      enumerable: true,
                      configurable: true
                  });
              }
          }
          for (var attr in xhr)
              define(attr);
          for (var j = 0; j < standardAttrs.length; ++j) {
              if (standardAttrs[j] in xhr)
                  define(standardAttrs[j]);
          }
          xhr.getProxy = function () {
              return that;
          };
          // Not enumerable, so that serializing the proxy xhr (eg. axios
          // `response.request`) does not walk into the origin xhr (#95).
          Object.defineProperty(this, OriginXhr, { value: xhr, writable: true, configurable: true });
          Object.defineProperty(this, 'xhr', { value: xhr, writable: true, configurable: true });
      };
      // The hooked class gets a prototype of its own. Methods read from
      // `XMLHttpRequest.prototype` (eg. `XMLHttpRequest.prototype.open`) and applied
      // to a proxy xhr are forwarded to the origin xhr (#133), and the native
      // prototype (its `constructor`) is left untouched.
      var originPrototype = RealXhr.prototype;
      var hookPrototype = Object.create(originPrototype);
      var prototypeMethods = Object.create(null);
      Object.defineProperty(hookPrototype, 'constructor', {
          value: HookXMLHttpRequest,
          writable: true,
          configurable: true
      });
      for (var name in originPrototype) {
          var type = "";
          try {
              type = typeof originPrototype[name]; // accessors throw on the prototype
          }
          catch (e) {
          }
          if (type === "function" && !isEventHandlerName(name)) {
              prototypeMethods[name] = true;
              Object.defineProperty(hookPrototype, name, {
                  value: hookFunction(name),
                  writable: true,
                  enumerable: true,
                  configurable: true
              });
          }
      }
      HookXMLHttpRequest.prototype = hookPrototype;
      // `new originXhr() instanceof XMLHttpRequest` stays true while hooking.
      if (typeof Symbol === 'function' && Symbol.hasInstance) {
          Object.defineProperty(HookXMLHttpRequest, Symbol.hasInstance, {
              value: function (obj) {
                  return obj instanceof RealXhr;
              },
              configurable: true
          });
      }
      win.XMLHttpRequest = HookXMLHttpRequest;
      Object.assign(win.XMLHttpRequest, { UNSENT: 0, OPENED: 1, HEADERS_RECEIVED: 2, LOADING: 3, DONE: 4 });
      // Generate getter for attributes of xhr
      function getterFactory(attr) {
          return function () {
              var originValue = this[OriginXhr][attr];
              // [EN] A value the proxy holds stays valid after `unHook`: a request that finished through native code is read
              //      from the proxy, the origin xhr was never opened. [CN] 代理持有的值在 `unHook` 之后仍然有效：由原生完成的请求
              //      从代理读取，原始 xhr 从未 open。
              if (hooking || this.hasOwnProperty(attr + "_")) {
                  var v = this.hasOwnProperty(attr + "_") ? this[attr + "_"] : originValue;
                  var attrGetterHook = (proxy[attr] || {})["getter"];
                  return attrGetterHook && attrGetterHook(v, this) || v;
              }
              else {
                  return originValue;
              }
          };
      }
      // Generate setter for attributes of xhr; by this we have an opportunity
      // to hookAjax event callbacks （eg: `onload`） of xhr;
      function setterFactory(attr) {
          return function (v) {
              var xhr = this[OriginXhr];
              if (hooking) {
                  var that = this;
                  var hook = proxy[attr];
                  // hookAjax  event callbacks such as `onload`、`onreadystatechange`...
                  if (isEventHandlerName(attr)) {
                      that[attr + "_"] = v;
                      xhr[attr] = function (e) {
                          e = configEvent(e, that);
                          var ret = proxy[attr] && proxy[attr].call(that, xhr, e);
                          // The callback may have been reset to null, jQuery does so
                          // when a request completes (#29, #40).
                          ret || (typeof v === 'function' && v.call(that, e));
                      };
                  }
                  else {
                      //If the attribute isn't writable, generate proxy attribute
                      var attrSetterHook = (hook || {})["setter"];
                      v = attrSetterHook && attrSetterHook(v, that) || v;
                      this[attr + "_"] = v;
                      try {
                          // Not all attributes of xhr are writable(setter may undefined).
                          xhr[attr] = v;
                      }
                      catch (e) {
                      }
                  }
              }
              else {
                  try {
                      // A request still in flight after unHook may write a readonly
                      // attribute such as `readyState` (#132). Its result is kept on the
                      // proxy: the origin xhr was never opened.
                      if (responseAttrs.indexOf(attr) >= 0) {
                          this[attr + "_"] = v;
                      }
                      xhr[attr] = v;
                  }
                  catch (e) {
                  }
              }
          };
      }
      // Hook methods of xhr.
      function hookFunction(fun) {
          return function () {
              var xhr = this && this[OriginXhr];
              if (!xhr)
                  throw new TypeError('Illegal invocation');
              var args = [].slice.call(arguments);
              if (proxy[fun] && hooking) {
                  var ret = proxy[fun].call(this, args, xhr);
                  // If the proxy return value exists, return it directly,
                  // otherwise call the function of xhr.
                  if (ret)
                      return ret;
              }
              return xhr[fun].apply(xhr, args);
          };
      }
      function unHook() {
          hooking = false;
          if (win.XMLHttpRequest === HookXMLHttpRequest) {
              win.XMLHttpRequest = originXhr;
              originXhr = undefined;
          }
      }
      // Return the real XMLHttpRequest and unHook func
      return { originXhr: originXhr, unHook: unHook };
  }
  // ---- cyl-ajax-hook/src/xhr-proxy.js
  var eventLoad = events[0], eventLoadEnd = events[1], eventTimeout = events[2], eventError = events[3], eventReadyStateChange = events[4], eventAbort = events[5];
  var prototype = 'prototype';
  // Response state kept on the proxy xhr, cleared when the xhr is opened again.
  var responseAttrs = ['readyState', 'status', 'statusText', 'response', 'responseText', 'responseURL'];
  function proxy(proxy, win) {
      win = win || window;
      return proxyAjax(proxy, win);
  }
  function trim(str) {
      return str.replace(/^\s+|\s+$/g, '');
  }
  function getEventTarget(xhr) {
      // A DocumentFragment is an EventTarget which is cheaper than an element.
      return xhr.watcher || (xhr.watcher = typeof document.createDocumentFragment === 'function' ?
          document.createDocumentFragment() : document.createElement('a'));
  }
  // Listeners added by `addEventListener`, by event type: [{listener, wrapper}]
  function getListeners(xhr, type) {
      var all = xhr.listeners || (xhr.listeners = {});
      return all[type] || (all[type] = []);
  }
  function indexOfListener(list, listener) {
      for (var i = 0; i < list.length; ++i) {
          if (list[i].listener === listener)
              return i;
      }
      return -1;
  }
  function triggerListener(xhr, name) {
      var xhrProxy = xhr.getProxy();
      var callback = 'on' + name + '_';
      var event = configEvent({ type: name }, xhrProxy);
      typeof xhrProxy[callback] === 'function' && xhrProxy[callback](event);
      var evt;
      if (typeof (Event) === 'function') {
          evt = new Event(name, { bubbles: false });
      }
      else {
          // https://stackoverflow.com/questions/27176983/dispatchevent-not-working-in-ie11
          evt = document.createEvent('Event');
          evt.initEvent(name, false, true);
      }
      getEventTarget(xhr).dispatchEvent(evt);
  }
  function Handler(xhr, arg) {
      this.xhr = xhr;
      this.xhrProxy = xhr.getProxy();
      // The value the hook was called with, `next()` falls back to it (#53).
      this.arg = arg;
  }
  Handler[prototype] = Object.create({
      resolve: function resolve(response) {
          var xhrProxy = this.xhrProxy;
          var xhr = this.xhr;
          response = response || {};
          xhrProxy.readyState = 4;
          xhr.resHeader = response.headers || {};
          xhrProxy.response = xhrProxy.responseText = response.response;
          xhrProxy.statusText = response.statusText;
          xhrProxy.status = response.status;
          // [EN] The URL after the redirects, as `responseURL` of a browser request. [CN] 重定向之后的 URL，即浏览器请求的 `responseURL`。
          if (typeof response.responseURL === 'string') {
              xhrProxy.responseURL = response.responseURL;
          }
          triggerListener(xhr, eventReadyStateChange);
          triggerListener(xhr, eventLoad);
          triggerListener(xhr, eventLoadEnd);
      },
      reject: function reject(error) {
          var xhrProxy = this.xhrProxy;
          var xhr = this.xhr;
          xhrProxy.readyState = 4;
          xhrProxy.status = 0;
          // Same order as the browser: readystatechange(4), then the error event.
          // Callers which only listen to `onreadystatechange` (eg. SockJS) would
          // wait forever otherwise (#88, #112, #134).
          triggerListener(xhr, eventReadyStateChange);
          triggerListener(xhr, (error && error.type) || eventError);
          triggerListener(xhr, eventLoadEnd);
      }
  });
  function makeHandler(next) {
      function sub(xhr, arg) {
          Handler.call(this, xhr, arg);
      }
      sub[prototype] = Object.create(Handler[prototype]);
      sub[prototype].next = next;
      return sub;
  }
  var RequestHandler = makeHandler(function (rq) {
      var xhr = this.xhr;
      rq = rq || xhr.config;
      // The origin xhr is opened now, its own readyState is valid from here on.
      delete this.xhrProxy['readyState_'];
      xhr.open(rq.method, rq.url, rq.async !== false, rq.user, rq.password);
      // After `open`: the state is OPENED again, so the assignment is also legal
      // when the xhr is reused or `next` is called a second time (#97).
      if (rq.withCredentials !== undefined && xhr.withCredentials !== rq.withCredentials) {
          xhr.withCredentials = rq.withCredentials;
      }
      for (var key in rq.headers) {
          xhr.setRequestHeader(key, rq.headers[key]);
      }
      xhr.send(rq.body);
  });
  var ResponseHandler = makeHandler(function (response) {
      this.resolve(response || this.arg);
  });
  var ErrorHandler = makeHandler(function (error) {
      this.reject(error || this.arg);
  });
  function proxyAjax(proxy, win) {
      var onFilter = proxy.onFilter, onRequest = proxy.onRequest, onResponse = proxy.onResponse, onError = proxy.onError;
      function getResponseData(xhrProxy) {
          var responseType = xhrProxy.responseType;
          if (!responseType || responseType === 'text') {
              return xhrProxy.responseText;
          }
          // reference: https://shanabrian.com/web/html-css-js-technics/js-ie10-ie11-xhr-json-string.php
          // reference: https://github.com/axios/axios/issues/2390
          // json - W3C standard - xhrProxy.response = JSON object; responseText is unobtainable
          // For details, see https://github.com/wendux/ajax-hook/issues/117
          // IE 9, 10 & 11 - only responseText
          var response = xhrProxy.response;
          if (responseType === 'json' && !response) {
              try {
                  return JSON.parse(xhrProxy.responseText);
              }
              catch (e) {
                  console.warn(e);
              }
          }
          return response;
      }
      function handleResponse(xhr, xhrProxy) {
          var ret = {
              response: getResponseData(xhrProxy),
              status: xhrProxy.status,
              statusText: xhrProxy.statusText,
              config: xhr.config,
              headers: xhr.resHeader || xhr.getAllResponseHeaders().split('\r\n').reduce(function (ob, str) {
                  if (str === "")
                      return ob;
                  var m = str.split(":");
                  ob[m.shift()] = trim(m.join(':'));
                  return ob;
              }, {})
          };
          var handler = new ResponseHandler(xhr, ret);
          if (!onResponse || xhr.bypass)
              return handler.resolve(ret);
          onResponse(ret, handler);
      }
      function onerror(xhr, xhrProxy, error, errorType) {
          error = { config: xhr.config, error: error, type: errorType };
          var handler = new ErrorHandler(xhr, error);
          if (onError && !xhr.bypass) {
              onError(error, handler);
          }
          else {
              handler.next(error);
          }
      }
      function preventXhrProxyCallback() {
          return true;
      }
      function errorCallback(errorType) {
          return function (xhr, e) {
              onerror(xhr, this, e, errorType);
              return true;
          };
      }
      function stateChangeCallback(xhr, xhrProxy) {
          if (xhr.readyState === 4 && xhr.status !== 0) {
              handleResponse(xhr, xhrProxy);
          }
          else if (xhr.readyState !== 4) {
              triggerListener(xhr, eventReadyStateChange);
          }
          return true;
      }
      // The hooks only see an event of the origin xhr when a callback is set for
      // it. Callbacks the page did not set are set here, otherwise a network
      // error, a timeout or an abort would never reach `onError` nor the page
      // (#33, #88, #112, #134).
      function watchOriginXhr(xhr, xhrProxy) {
          var evName = 'on' + eventReadyStateChange;
          if (!xhr[evName]) {
              xhr[evName] = function () {
                  return stateChangeCallback(xhr, xhrProxy);
              };
          }
          var errorEvents = [eventError, eventTimeout, eventAbort];
          for (var i = 0; i < errorEvents.length; ++i) {
              (function (errorType) {
                  if (!xhr['on' + errorType]) {
                      xhr['on' + errorType] = function (e) {
                          onerror(xhr, xhrProxy, e, errorType);
                      };
                  }
              })(errorEvents[i]);
          }
      }
      // Whether `onRequest` takes over this request.
      function intercepted(xhr) {
          return !!onRequest && !xhr.bypass;
      }
      var _a = hook({
          onload: preventXhrProxyCallback,
          onloadend: preventXhrProxyCallback,
          onerror: errorCallback(eventError),
          ontimeout: errorCallback(eventTimeout),
          onabort: errorCallback(eventAbort),
          onreadystatechange: function (xhr) {
              return stateChangeCallback(xhr, this);
          },
          open: function open(args, xhr) {
              var _this = this;
              var config = xhr.config = { headers: {} };
              config.method = args[0];
              config.url = args[1];
              config.async = args[2];
              config.user = args[3];
              config.password = args[4];
              // Not enumerable: `config` and `xhr` reference each other, which made
              // `JSON.stringify(config)` throw (#95, #116).
              Object.defineProperty(config, 'xhr', {
                  value: xhr,
                  writable: true,
                  enumerable: false,
                  configurable: true
              });
              // The xhr may be opened again, drop the result of the previous request.
              for (var i = 0; i < responseAttrs.length; ++i) {
                  delete _this[responseAttrs[i] + '_'];
              }
              xhr.resHeader = null;
              // `onFilter` returning false hands the request back untouched: none of
              // onRequest, onResponse, onError is called for it (#118).
              xhr.bypass = !!onFilter && onFilter(config) === false;
              watchOriginXhr(xhr, _this);
              // 如果有请求拦截器，则在调用onRequest后再打开链接。因为onRequest最佳调用时机是在send前，
              // 所以我们在send拦截函数中再手动调用open，因此返回true阻止xhr.open调用。
              //
              // 如果没有请求拦截器，则不用阻断xhr.open调用
              if (intercepted(xhr)) {
                  // The origin xhr is not opened before `handler.next`, the page
                  // nevertheless expects OPENED after calling `open`.
                  _this['readyState_'] = 1;
                  // [EN] A synchronous request gets no state from native code before its answer: the browser's first
                  //      `readystatechange` (readyState 1) is raised here. An asynchronous one gets it from native code.
                  // [CN] 同步请求在应答之前收不到原生状态：浏览器的第一个 `readystatechange`（readyState 1）在此触发；异步请求由原生触发。
                  if (config.async === false) {
                      triggerListener(xhr, eventReadyStateChange);
                  }
                  return true;
              }
          },
          send: function (args, xhr) {
              var config = xhr.config;
              if (!config)
                  return;
              // Read from the proxy xhr: a value set while the origin xhr could not
              // take it (not opened yet, or done) is only kept there (#97).
              config.withCredentials = this.withCredentials;
              config.body = args[0];
              if (intercepted(xhr)) {
                  // In 'onRequest', we may call XHR's event handler, such as `xhr.onload`.
                  // However, XHR's event handler may not be set until xhr.send is called in
                  // the user's code, so we use `setTimeout` to avoid this situation
                  // [EN] Counted until native code has the request, so a switch-off in between waits (see `enableAjaxHook`).
                  // [CN] 计数到原生拿到请求为止，这期间的关闭会等待（见 `enableAjaxHook`）。
                  var counter = window;
                  counter.cylPendingSends = (counter.cylPendingSends || 0) + 1;
                  var req = function () {
                      counter.cylPendingSends--;
                      onRequest(config, new RequestHandler(xhr, config));
                  };
                  config.async === false ? req() : setTimeout(req);
                  return true;
              }
          },
          setRequestHeader: function (args, xhr) {
              if (!xhr.config)
                  return;
              // Collect request headers
              xhr.config.headers[args[0].toLowerCase()] = args[1];
              if (intercepted(xhr))
                  return true;
          },
          addEventListener: function (args, xhr) {
              // args = (type: string, listener: EventListener, options?: any)
              var _this = this;
              var type = args[0];
              if (events.indexOf(type) !== -1) {
                  var listener = args[1];
                  var options = args[2];
                  if (!listener)
                      return true;
                  var list = getListeners(xhr, type);
                  // The same listener is only added once, as the browser does.
                  if (indexOfListener(list, listener) !== -1)
                      return true;
                  var target = getEventTarget(xhr);
                  var wrapper = function (e) {
                      var event = configEvent(e, _this);
                      event.type = type;
                      event.isTrusted = true;
                      if (options && typeof options === 'object' && options.once) {
                          var index = indexOfListener(list, listener);
                          if (index !== -1)
                              list.splice(index, 1);
                          target.removeEventListener(type, wrapper, false);
                      }
                      if (typeof listener === 'function') {
                          listener.call(_this, event);
                      }
                      else if (typeof listener.handleEvent === 'function') {
                          listener.handleEvent(event);
                      }
                  };
                  list.push({ listener: listener, wrapper: wrapper });
                  target.addEventListener(type, wrapper, false);
                  return true;
              }
          },
          removeEventListener: function (args, xhr) {
              // args = (type: string, listener: EventListener, options?: any)
              var type = args[0];
              if (events.indexOf(type) !== -1) {
                  var list = getListeners(xhr, type);
                  var index = indexOfListener(list, args[1]);
                  if (index !== -1) {
                      getEventTarget(xhr).removeEventListener(type, list[index].wrapper, false);
                      list.splice(index, 1);
                  }
                  return true;
              }
          },
          getAllResponseHeaders: function (_, xhr) {
              var headers = xhr.resHeader;
              if (headers) {
                  var header = "";
                  for (var key in headers) {
                      header += key + ': ' + headers[key] + '\r\n';
                  }
                  return header;
              }
          },
          getResponseHeader: function (args, xhr) {
              var headers = xhr.resHeader;
              if (headers) {
                  return headers[(args[0] || '').toLowerCase()];
              }
          }
      }, win), originXhr = _a.originXhr, unHook = _a.unHook;
      return {
          originXhr: originXhr,
          unProxy: unHook
      };
  }
  // ===========================================================================
  // [EN] Part 2: the bridge hook. It runs on the engine above (`proxy`): `onRequest` hands the request to the native
  //      `ajax` module instead of the origin xhr, and the answer of native code ends in `handler.resolve` or
  //      `handler.reject`, so the page sees the same events as with a browser request: readystatechange, load, error,
  //      timeout, abort and loadend, through `on…` callbacks and through `addEventListener`.
  // [CN] 第二部分：桥接 hook。它运行在上面的引擎（`proxy`）之上：`onRequest` 把请求交给原生 `ajax` 模块而不是原始 xhr，
  //      原生的结果通过 `handler.resolve` 或 `handler.reject` 结束，页面收到的事件与浏览器请求一致：readystatechange、load、
  //      error、timeout、abort、loadend，`on…` 回调与 `addEventListener` 都能收到。
  // ===========================================================================
  // [EN] What the bridge keeps for one request, on its `config` (a new `config` is made by every `open`). Not enumerable:
  //      `JSON.stringify(config)` stays what the engine promises.
  // [CN] 桥接为一次请求保存的状态，挂在 `config` 上（每次 `open` 都会新建 `config`）。不可枚举：`JSON.stringify(config)`
  //      的结果保持引擎承诺的样子。
  function requestState(config) {
      if (!config.cylRequest) {
          Object.defineProperty(config, 'cylRequest', { value: {}, writable: true, enumerable: false, configurable: true });
      }
      return config.cylRequest;
  }
  // [EN] Header names in lower case: the engine looks a response header up by its lower-case name.
  // [CN] 头名转为小写：引擎按小写名查找响应头。
  function lowerCaseHeaders(headers) {
      var result = {};
      for (var name in (headers || {})) {
          result[String(name).toLowerCase()] = headers[name];
      }
      return result;
  }
  // [EN] Ends a request with an error event (`error`, `timeout` or `abort`): readystatechange (4), the event, loadend.
  // [CN] 以错误事件（`error`、`timeout` 或 `abort`）结束请求：readystatechange (4)、该事件、loadend。
  function finishWithError(xhr, type, message) {
      var error = { config: xhr.config, error: message, type: type };
      new ErrorHandler(xhr, error).reject(error);
  }
  /**
   * AJAX 相关方法
   */
  var _CYLJSBridgeXHR = /** @class */ (function () {
      function _CYLJSBridgeXHR() {
      }
      // 静态属性和方法
      _CYLJSBridgeXHR.moduleName = 'ajax';
      // [EN] A random start in a large range: every frame (and every page) counts from its own start, and native code
      //      keys requests by id, so two frames must not pick overlapping ranges (PR 4 review).
      // [CN] 在较大范围内随机起始：每个 frame（以及每个页面）从各自的起点计数，而原生按 id 存放请求，因此两个 frame
      //      不能选到重叠的区间（PR 4 评审）。
      _CYLJSBridgeXHR.globalId = Math.floor(Math.random() * 1000000000);
      // [EN] The requests native code has not finished yet, by id: {id, xhr, handler, config}.
      // [CN] 原生尚未完成的请求，按 id 存放：{id, xhr, handler, config}。
      _CYLJSBridgeXHR.cache = {};
      // [EN] Takes the hook off again; set while the hook is installed.
      // [CN] 卸载 hook 的函数；hook 安装期间有值。
      _CYLJSBridgeXHR.unProxy = null;
      _CYLJSBridgeXHR.unProxyWhenIdle = false;
      /**
       * 用于处理来自 native 的异步回调
       */
      _CYLJSBridgeXHR.setProperties = function (response) {
          var jsonObj;
          if (typeof response == "string") {
              jsonObj = JSON.parse(response);
          }
          else {
              jsonObj = response;
          }
          var record = jsonObj ? _CYLJSBridgeXHR.cache[jsonObj.id] : null;
          if (record) {
              _CYLJSBridgeXHR.applyNativeState(record, jsonObj);
          }
          // 处理有 iframe 的情况
          CYLJSBridgeIframe.dispatchMessage(response);
      };
      /**
       * [EN] One state of a request, as native code reports it: {id, readyState, status, statusText, headers,
       *      responseText, errorType}.
       * [CN] 原生上报的一次请求状态：{id, readyState, status, statusText, headers, responseText, errorType}。
       */
      _CYLJSBridgeXHR.applyNativeState = function (record, state) {
          var xhr = record.xhr;
          var xhrProxy = record.handler.xhrProxy;
          var readyState = state.readyState;
          if (readyState === 4) {
              _CYLJSBridgeXHR.forget(record);
              // [EN] `errorType` says which event the page gets; native code older than this field reports a failure as
              //      status 0.
              // [CN] `errorType` 决定页面收到哪个事件；没有该字段的旧原生代码以 status 0 表示失败。
              if (state.errorType || state.status === 0) {
                  var type = state.errorType || eventError;
                  // [EN] A page which set no `xhr.timeout` has no timeout: when native code gives up on its own, the page
                  //      gets `error`, as in a browser.
                  // [CN] 页面没有设置 `xhr.timeout` 时不存在超时：原生自行放弃时，页面收到 `error`，与浏览器一致。
                  if (type === eventTimeout && !requestState(record.config).timeout) {
                      type = eventError;
                  }
                  finishWithError(xhr, type, state.statusText);
                  return;
              }
              var body = state.responseText;
              if (typeof state.responseBase64 === 'string') {
                  // [EN] A binary answer (native code that knows `responseType`): bytes, not a decoded string.
                  // [CN] 二进制应答（支持 `responseType` 的原生代码）：字节，而不是解码后的字符串。
                  var binary = window.atob(state.responseBase64);
                  var bytes = new Uint8Array(binary.length);
                  for (var i = 0; i < binary.length; i++) {
                      bytes[i] = binary.charCodeAt(i);
                  }
                  var headers = lowerCaseHeaders(state.headers) || {};
                  body = xhrProxy.responseType === 'blob' ? new Blob([bytes], { type: headers['content-type'] || '' }) : bytes.buffer;
              }
              else if (xhrProxy.responseType === 'json') {
                  try {
                      body = JSON.parse(state.responseText);
                  }
                  catch (e) {
                      body = null;
                  }
              }
              record.handler.resolve({
                  config: record.config,
                  response: body,
                  status: state.status,
                  statusText: state.statusText,
                  responseURL: state.responseURL,
                  headers: lowerCaseHeaders(state.headers)
              });
              return;
          }
          // [EN] OPENED, HEADERS_RECEIVED and LOADING: the engine has no step for them, because with a browser request
          //      the origin xhr reports them itself.
          // [CN] OPENED、HEADERS_RECEIVED、LOADING：引擎没有对应步骤，因为浏览器请求时由原始 xhr 自己上报。
          if (readyState >= 2) {
              xhrProxy.status = state.status;
              xhrProxy.statusText = state.statusText;
              if (state.headers) {
                  xhr.resHeader = lowerCaseHeaders(state.headers);
              }
          }
          xhrProxy.readyState = readyState;
          triggerListener(xhr, eventReadyStateChange);
          if (readyState === 3) {
              // [EN] `progress` is not one of the engine's events: its callbacks and listeners are on the origin xhr.
              // [CN] `progress` 不在引擎的事件列表里：它的回调与监听都在原始 xhr 上。
              var progress = void 0;
              if (typeof (Event) === 'function') {
                  progress = new Event('progress');
              }
              else {
                  progress = document.createEvent('Event');
                  progress.initEvent('progress', false, true);
              }
              xhr.dispatchEvent(progress);
          }
      };
      /**
       * [EN] The request is over for the page: no later message of native code reaches it.
       * [CN] 对页面而言请求已结束：之后原生的消息不再送达。
       */
      _CYLJSBridgeXHR.forget = function (record) {
          delete _CYLJSBridgeXHR.cache[record.id];
          if (_CYLJSBridgeXHR.unProxyWhenIdle && Object.keys(_CYLJSBridgeXHR.cache).length === 0) {
              _CYLJSBridgeXHR.enableAjaxHook(false);
          }
          var state = requestState(record.config);
          state.done = true;
          if (state.timer) {
              clearTimeout(state.timer);
              state.timer = null;
          }
      };
      /**
       * 删除已经已经处理过的请求
       */
      _CYLJSBridgeXHR.deleteObject = function (id) {
          if (_CYLJSBridgeXHR.cache[id]) {
              delete _CYLJSBridgeXHR.cache[id];
          }
      };
      /**
       * 安装 AJAX Proxy
       * [EN] The engine is ajax-hook 3.1.0 with its open issues and pull requests applied (the folder `cyl-ajax-hook`),
       *      also reachable for the page as `window._CYLJSBridgeAjaxProxy` ({hook, proxy, version}).
       * [CN] 引擎为 ajax-hook 3.1.0 并应用了其未关闭的 issue 与 PR（即 `cyl-ajax-hook` 文件夹），页面也可通过
       *      `window._CYLJSBridgeAjaxProxy`（{hook, proxy, version}）使用。
       */
      _CYLJSBridgeXHR.setupHook = function () {
          window._CYLJSBridgeAjaxProxy = {
              hook: hook,
              proxy: proxy,
              version: version
          };
      };
      /**
       * [EN] A request the bridge leaves to the origin xhr (`onFilter`): native code cannot read a `blob:` URL of the
       *      page, and a `data:` URL needs no network.
       * [CN] 桥接交还给原始 xhr 的请求（`onFilter`）：原生无法读取页面的 `blob:` URL，`data:` URL 不需要网络。
       */
      _CYLJSBridgeXHR.isLeftToThePage = function (url) {
          if (/^\s*(blob|data):/i.test(String(url))) {
              return true;
          }
          // [EN] Only http and https go to native code (a URLSession cannot answer another scheme): a page of a custom
          //      scheme such as an offline package (`cyl-offline://`) keeps its own requests. [CN] 只有 http 与 https
          //      交给原生（URLSession 无法应答其他 scheme）：自定义 scheme 的页面（例如离线包 `cyl-offline://`）自己发请求。
          try {
              return !/^https?:$/i.test(new URL(String(url), document.baseURI).protocol);
          }
          catch (e) {
              return false;
          }
      };
      /**
       * [EN] Hands one request to native code. Called by the engine after the page called `send`.
       * [CN] 把一次请求交给原生。页面调用 `send` 之后由引擎调用。
       */
      _CYLJSBridgeXHR.sendToNative = function (config, handler) {
          var xhr = handler.xhr;
          var xhrProxy = handler.xhrProxy;
          var state = requestState(config);
          if (state.aborted) { // [EN] aborted between `send` and now [CN] 在 `send` 之后、此刻之前已被中止
              return;
          }
          var id = _CYLJSBridgeXHR.globalId++; // 请求 id 计数加 1；同一个 xhr 再次发送时使用新的 id
          var record = { id: id, xhr: xhr, handler: handler, config: config };
          state.id = id;
          _CYLJSBridgeXHR.cache[id] = record;
          // [EN] `open(method, url)` without the third argument is an asynchronous request.
          // [CN] `open(method, url)` 不传第三个参数时是异步请求。
          var requestAsync = config.async !== false;
          var timeout = requestAsync ? (Number(xhrProxy.timeout) || 0) : 0;
          state.timeout = timeout;
          window.CYLJSBridge.call(_CYLJSBridgeXHR.moduleName, 'open', {
              "id": id,
              "method": config.method,
              "url": String(config.url),
              "scheme": window.location.protocol,
              "host": window.location.hostname,
              "port": window.location.port,
              "href": window.location.href,
              "referer": document.referrer != "" ? document.referrer : null,
              "useragent": navigator.userAgent,
              "async": requestAsync,
              "withCredentials": !!config.withCredentials
          });
          for (var headerName in config.headers) {
              window.CYLJSBridge.call(_CYLJSBridgeXHR.moduleName, 'setRequestHeader', {
                  "id": id,
                  "headerName": headerName,
                  "headerValue": config.headers[headerName]
              });
          }
          if (state.mimeType) {
              window.CYLJSBridge.call(_CYLJSBridgeXHR.moduleName, 'overrideMimeType', {
                  "id": id,
                  "mimetype": state.mimeType
              });
          }
          if (timeout > 0) {
              // [EN] `xhr.timeout` counts the whole request, so the timer runs here; native code gets the value too and
              //      does not give up earlier.
              // [CN] `xhr.timeout` 计的是整个请求的时间，因此计时器放在这里；该值也会传给原生，使其不会更早放弃。
              state.timer = setTimeout(function () {
                  state.timer = null;
                  if (state.done) {
                      return;
                  }
                  _CYLJSBridgeXHR.forget(record);
                  window.CYLJSBridge.call(_CYLJSBridgeXHR.moduleName, 'abort', { "id": id });
                  finishWithError(xhr, eventTimeout);
              }, timeout);
          }
          var body = config.body;
          var bodyRequest = {
              id: id,
              bodyType: "String",
              value: null,
              timeout: timeout,
              responseType: xhrProxy.responseType || ""
          };
          function sendBody(bodyRequest, requestAsync) {
              if (requestAsync === void 0) { requestAsync = true; }
              /*
                  ajax 同步请求只支持纯文本数据，不支持 Blob 和 FormData 数据。
                  如果要支持的话，必须使用 FileReaderSync 对象，但是该对象只在 workers 里可用，
                  因为在主线程里进行同步 I/O 操作可能会阻塞用户界面。
                  https://developer.mozilla.org/zh-CN/docs/Web/API/FileReaderSync
              */
              if (state.done) { // [EN] aborted or timed out while the body was read [CN] 读取 body 期间已中止或超时
                  return;
              }
              if (requestAsync) { // 异步 send 请求
                  window.CYLJSBridge.call(_CYLJSBridgeXHR.moduleName, 'send', bodyRequest);
                  return;
              }
              // 同步 send 请求
              var response = window.CYLJSBridge.syncCall(_CYLJSBridgeXHR.moduleName, 'send', bodyRequest);
              // 处理请求回来的结果
              _CYLJSBridgeXHR.setProperties(response);
          }
          if (body === undefined || body === null) {
              bodyRequest.value = null;
          }
          else if (typeof Document !== 'undefined' && body instanceof Document) {
              // [EN] A Document is sent as its serialised markup. [CN] Document 以序列化后的标记发送。
              bodyRequest.value = new XMLSerializer().serializeToString(body);
          }
          else if (ArrayBuffer.isView(body)) { // FIX: issue #82 [EN] typed array / DataView [CN] 类型化数组 / DataView
              bodyRequest.bodyType = "ArrayBuffer";
              bodyRequest.value = CYLJSBridgeUtil.convertArrayBufferToBase64(CYLJSBridgeUtil.convertArrayBufferViewToArrayBuffer(body));
          }
          else if (typeof URLSearchParams !== 'undefined' && body instanceof URLSearchParams) {
              // [EN] URLSearchParams: a form-urlencoded string. [CN] URLSearchParams：form-urlencoded 字符串。
              bodyRequest.formEnctype = "application/x-www-form-urlencoded";
              bodyRequest.value = body.toString();
          }
          else if (body instanceof ArrayBuffer) { // 说明是 ArrayBuffer，转成 base64
              bodyRequest.bodyType = "ArrayBuffer";
              bodyRequest.value = CYLJSBridgeUtil.convertArrayBufferToBase64(body);
          }
          else if (body instanceof Blob) { // 说明是 Blob，转成 base64
              bodyRequest.bodyType = "Blob";
              var fileReader = new FileReader();
              fileReader.onload = function (ev) {
                  var base64 = ev.target.result;
                  bodyRequest.value = base64;
                  sendBody(bodyRequest);
              };
              fileReader.readAsDataURL(body);
              return;
          }
          else if (body instanceof FormData) { // 说明是表单
              bodyRequest.bodyType = "FormData";
              bodyRequest.formEnctype = "multipart/form-data";
              CYLJSBridgeUtil.convertFormDataToJson(body, function (json) {
                  bodyRequest.value = json;
                  sendBody(bodyRequest);
              });
              return;
          }
          else { // 说明是字符串或者json
              bodyRequest.value = body;
          }
          sendBody(bodyRequest, requestAsync);
      };
      /**
       * [EN] `abort` and `overrideMimeType` of a request native code sends. The engine has no hook for them; its
       *      prototype is made so that a method put on `XMLHttpRequest.prototype` after hooking runs (#133).
       * [CN] 由原生发送的请求的 `abort` 与 `overrideMimeType`。引擎没有它们的 hook；引擎的原型保证 hook 之后放到
       *      `XMLHttpRequest.prototype` 上的方法会被执行（#133）。
       */
      _CYLJSBridgeXHR.patchPrototype = function () {
          var hookedPrototype = window.XMLHttpRequest.prototype;
          var engineAbort = hookedPrototype.abort;
          var engineOverrideMimeType = hookedPrototype.overrideMimeType;
          // [EN] The request of this proxy xhr when native code sends it, else null (not opened, or left to the page).
          // [CN] 该代理 xhr 由原生发送时返回其请求配置，否则返回 null（未 open，或交还给页面）。
          function nativeConfig(xhrProxy) {
              var xhr = xhrProxy && xhrProxy.xhr;
              return (_CYLJSBridgeXHR.unProxy && xhr && xhr.config && !xhr.bypass) ? xhr.config : null;
          }
          hookedPrototype.abort = function () {
              var config = nativeConfig(this);
              if (!config) {
                  return engineAbort.apply(this, arguments);
              }
              var state = requestState(config);
              // [EN] Only a request in flight has something to abort: `send` was called (the engine then sets
              //      `config.body`) and no result has reached the page.
              // [CN] 只有进行中的请求才需要中止：已调用 `send`（引擎此时会设置 `config.body`）且结果尚未到达页面。
              if (!('body' in config) || state.done || state.aborted) {
                  return;
              }
              state.aborted = true;
              var record = _CYLJSBridgeXHR.cache[state.id];
              if (record) {
                  _CYLJSBridgeXHR.forget(record);
                  window.CYLJSBridge.call(_CYLJSBridgeXHR.moduleName, 'abort', { "id": state.id });
              }
              state.done = true;
              finishWithError(this.xhr, eventAbort);
              // [EN] After the events of an abort the state is UNSENT. [CN] abort 的事件之后状态为 UNSENT。
              this.readyState = 0;
          };
          hookedPrototype.overrideMimeType = function () {
              var config = nativeConfig(this);
              if (!config) {
                  return engineOverrideMimeType.apply(this, arguments);
              }
              requestState(config).mimeType = arguments[0];
          };
      };
      /**
       * 是否开启 ajax hook
       */
      _CYLJSBridgeXHR.enableAjaxHook = function (enable) {
          if (!enable) {
              // [EN] Requests in flight finish first: after `unProxy` the proxy xhr reads the (never opened) origin xhr, so
              //      a request sent just before the switch-off would end as status 0. [CN] 进行中的请求先完成：`unProxy` 之后
              //      代理 xhr 读取的是（从未 open 的）原始 xhr，紧挨关闭之前发出的请求会以 status 0 结束。
              if (Object.keys(_CYLJSBridgeXHR.cache).length > 0 || window.cylPendingSends > 0) {
                  _CYLJSBridgeXHR.unProxyWhenIdle = true;
                  return;
              }
              _CYLJSBridgeXHR.unProxyWhenIdle = false;
              if (_CYLJSBridgeXHR.unProxy) {
                  var unProxy = _CYLJSBridgeXHR.unProxy;
                  _CYLJSBridgeXHR.unProxy = null;
                  unProxy();
              }
              return;
          }
          _CYLJSBridgeXHR.unProxyWhenIdle = false;
          if (_CYLJSBridgeXHR.unProxy) { // Avoid double hook
              return;
          }
          /**
           * https://developer.mozilla.org/zh-CN/docs/Web/API/XMLHttpRequest
           *
           * 1、hook 之后，每个 XMLHttpRequest 代理对象里面都会对应一个真正的 XMLHttpRequest 对象。
           * 2、onFilter 返回 false 的请求交还给真正的 XMLHttpRequest，不经过原生。
           * 3、其余请求在 send 之后进入 onRequest：真正的 XMLHttpRequest 不会被 open，请求由原生发送，
           *    结果经 setProperties 回到 handler.resolve / handler.reject。
           **/
          var result = proxy({
              onFilter: function (config) {
                  return !_CYLJSBridgeXHR.isLeftToThePage(config.url);
              },
              onRequest: function (config, handler) {
                  _CYLJSBridgeXHR.sendToNative(config, handler);
              }
          }, window);
          _CYLJSBridgeXHR.unProxy = result.unProxy;
          _CYLJSBridgeXHR.patchPrototype();
      };
      return _CYLJSBridgeXHR;
  }());

  /// <reference path="../types/index.d.ts" />
  var init = function () {
      if (window.CYLJSBridge) {
          return;
      }
      /**
       * CYLJSBridge 配置
       */
      var CYLJSBridgeConfig = /** @class */ (function () {
          function CYLJSBridgeConfig() {
          }
          CYLJSBridgeConfig.ajaxHook = false;
          CYLJSBridgeConfig.relaysPageSwitch = false;
          CYLJSBridgeConfig.cookieSetHook = true;
          CYLJSBridgeConfig.cookieGetHook = true;
          /**
           * 开启 ajax hook
           */
          CYLJSBridgeConfig.enableAjaxHook = function (enable, fromNative) {
              // [EN] A call made by the page (one argument) goes to the app first: the app stops or restarts the
              // [EN] interception of this web view and then calls back with the second argument set. Until then the page
              // [EN] keeps its hook, so a request sent in between keeps its body. (Before, the flag changed in the page only,
              // [EN] the app went on intercepting, and every POST after it lost its body.)
              // [CN] 页面自己的调用（一个参数）先发给 App：App 停止或恢复对本 WebView 的拦截，然后带着第二个参数回调。
              // [CN] 在此之前页面保持 hook，期间发出的请求仍保留 body。（此前只有页面内的标志改变，App 继续拦截，
              // [CN] 之后的每个 POST 都丢失 body。）
              // [EN] Only a native side that has called with the second argument (iOS) takes part in this relay: another
              // [EN] platform (Android) calls with one argument and the hook is switched directly.
              // [CN] 只有调用过带第二个参数的原生端（iOS）才参与此转发：其他平台（Android）以一个参数调用，直接切换 hook。
              if (fromNative) {
                  CYLJSBridgeConfig.relaysPageSwitch = true;
              }
              else if (CYLJSBridgeConfig.relaysPageSwitch) {
                  window.CYLJSBridge.call(_CYLJSBridgeXHR.moduleName, 'setAjaxHookEnabled', { enable: enable ? 1 : 0 });
                  return;
              }
              if (enable) {
                  CYLJSBridgeConfig.ajaxHook = true;
                  window._CYLJSBridgeXHR.enableAjaxHook(true);
                  enableFetchHook(true);
              }
              else {
                  CYLJSBridgeConfig.ajaxHook = false;
                  window._CYLJSBridgeXHR.enableAjaxHook(false);
                  enableFetchHook(false);
              }
          };
          /**
           * 开启 cookie set hook
           */
          CYLJSBridgeConfig.enableCookieSetHook = function (enable) {
              CYLJSBridgeConfig.cookieSetHook = enable;
          };
          /**
           * 开启 cookie get hook
           */
          CYLJSBridgeConfig.enableCookieGetHook = function (enable) {
              CYLJSBridgeConfig.cookieGetHook = enable;
          };
          /**
           * bridge Ready
           */
          CYLJSBridgeConfig.bridgeReady = function () {
              _CYLJSBridgeCOOKIE.ready();
              // 告诉 H5 新的 CYLJSBridge 已经 ready
              var CYLJSBridgeReadyEvent = document.createEvent("Events");
              CYLJSBridgeReadyEvent.initEvent("CYLJSBridgeReady");
              document.dispatchEvent(CYLJSBridgeReadyEvent);
          };
          return CYLJSBridgeConfig;
      }());
      // 初始化 CYLJSBridge 并设为全局对象
      window.CYLJSBridge = new CYLJSBridge();
      // 设置 CYLJSBridgeConfig 为全局对象
      window.CYLJSBridgeConfig = CYLJSBridgeConfig;
      // 设置 _CYLJSBridgeXHR 为全局对象
      window._CYLJSBridgeXHR = _CYLJSBridgeXHR;
      // iframe 内处理来自父 window 的消息
      CYLJSBridgeIframe.addMessageListener();
      CYLJSBridgeIframe.addAjaxMessageListener();
      // 安装 iframe hook： 设置 iframe 的 sandbox 属性
      CYLJSBridgeIframe.setupHook();
      // 安装 formData hook
      _CYLJSBridgeFormData.setupHook();
      // 安装 cookie hook
      _CYLJSBridgeCOOKIE.setupHook();
      // 安装 ajax hook
      _CYLJSBridgeXHR.setupHook();
      // JSBridge 安装完毕
      window.CYLJSBridgeConfig.bridgeReady();
  };
  init();
  var indexold = window.CYLJSBridge;

  return indexold;

}));
