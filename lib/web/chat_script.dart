// The page script that types a prompt into a chat site.

import "dart:convert";

/// Installs `window.__dictbundChat` with two functions:
///
/// - `fill(options)` waits for the input box, types `options.text` into it
///   and reports `{event: "filled"}`, or `{event: "noInput"}` when the box
///   never appears.
/// - `send(options)` makes sure the text is still there, then presses the
///   send button (or Enter in the box) and reports `{event: "sent"}`. The
///   button is pressed again, up to three times, only while the site hands
///   the question back unsent.
///
/// Reports go to the `WebDictionaryChat` JavaScript handler with the
/// `options.token` they were started with, so the app can ignore reports
/// from an earlier lookup. Nothing is ever sent unless `send` is called.
const webDictionaryChatScript = r"""
// BEGIN dictbund chat script
(function () {
  if (window.__dictbundChat) return;

  function report(message) {
    try {
      var bridge = window.flutter_inappwebview;
      if (bridge && bridge.callHandler) {
        bridge.callHandler('WebDictionaryChat', JSON.stringify(message));
      }
    } catch (e) {}
    if (window.__dictbundChatReports) window.__dictbundChatReports.push(message);
  }

  function wait(ms) {
    return new Promise(function (resolve) { setTimeout(resolve, ms); });
  }

  function findAll(selector) {
    try {
      return Array.prototype.slice.call(document.querySelectorAll(selector));
    } catch (e) {
      return [];
    }
  }

  function isVisible(el) {
    if (!el) return false;
    try {
      var cs = window.getComputedStyle(el);
      if (
        cs &&
        (cs.display === 'none' ||
          cs.visibility === 'hidden' ||
          cs.opacity === '0')
      ) {
        return false;
      }
      if (el.getBoundingClientRect) {
        var r = el.getBoundingClientRect();
        return r.width > 0 && r.height > 0;
      }
    } catch (e) {}
    return true;
  }

  function find(selector, accept) {
    var list = findAll(selector);
    for (var i = 0; i < list.length; i++) {
      var el = list[i];
      if ((!accept || accept(el)) && isVisible(el)) return el;
    }
    for (var j = 0; j < list.length; j++) {
      if (!accept || accept(list[j])) return list[j];
    }
    return null;
  }

  async function waitFor(selector, timeout, accept) {
    var waited = 0;
    while (true) {
      var el = find(selector, accept);
      if (el) return el;
      if (waited >= timeout) return null;
      await wait(200);
      waited += 200;
    }
  }

  function isRich(el) {
    if (el.isContentEditable) return true;
    var editable = el.getAttribute && el.getAttribute('contenteditable');
    if (editable !== null && editable !== undefined && editable !== 'false') {
      return true;
    }
    return el.tagName !== 'TEXTAREA' && el.tagName !== 'INPUT';
  }

  function currentText(el, rich) {
    var text = rich ? (el.innerText || el.textContent || '') : (el.value || '');
    return text.replace(/\s+/g, ' ').trim();
  }

  // Compared without whitespace: editors turn line breaks into paragraphs,
  // which some DOMs read back with no space between them.
  function holds(el, rich, text) {
    var want = text.replace(/\s+/g, '');
    var have = currentText(el, rich).replace(/\s+/g, '');
    if (!want) return !have;
    return have.indexOf(want.slice(0, 40)) !== -1;
  }

  function escapeHtml(text) {
    return text
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;');
  }

  function typePlain(el, text) {
    // Frameworks such as React watch the element's own value property, so
    // the value is set through the prototype's setter and then announced.
    var proto = Object.getPrototypeOf(el);
    var descriptor = null;
    while (proto && !descriptor) {
      descriptor = Object.getOwnPropertyDescriptor(proto, 'value');
      proto = Object.getPrototypeOf(proto);
    }
    if (descriptor && descriptor.set) {
      descriptor.set.call(el, text);
    } else {
      el.value = text;
    }
    el.dispatchEvent(new Event('input', { bubbles: true }));
    el.dispatchEvent(new Event('change', { bubbles: true }));
  }

  function typeRich(el, text) {
    el.focus();
    var done = false;
    try {
      var selection = window.getSelection();
      var range = document.createRange();
      range.selectNodeContents(el);
      selection.removeAllRanges();
      selection.addRange(range);
      if (document.execCommand) {
        done = document.execCommand('insertText', false, text);
      }
    } catch (e) {
      done = false;
    }
    if (done && holds(el, true, text)) return;
    // Editors that ignore insertText get one paragraph per line.
    el.innerHTML = text
      .split('\n')
      .map(function (line) {
        return '<p>' + (line ? escapeHtml(line) : '<br>') + '</p>';
      })
      .join('');
    el.dispatchEvent(new Event('input', { bubbles: true }));
  }

  function type(el, text) {
    var rich = isRich(el);
    if (rich) {
      typeRich(el, text);
    } else {
      el.focus();
      typePlain(el, text);
    }
    return rich;
  }

  function isStopButton(el) {
    var aria = ((el.getAttribute && el.getAttribute('aria-label')) || '').trim();
    if (/^(stop|停止)/i.test(aria)) return true;
    var testid = ((el.getAttribute && el.getAttribute('data-testid')) || '').trim();
    return testid === 'stop-button';
  }

  function usableSubmit(el, inputForm) {
    if (!el || el.disabled) return false;
    var aria = el.getAttribute && el.getAttribute('aria-disabled');
    if (aria === 'true') return false;
    if (!isVisible(el)) return false;
    if (isStopButton(el)) return false;
    if (inputForm && el.closest && el.closest('form') !== inputForm) {
      return false;
    }
    return true;
  }

  async function waitForSubmit(selector, inputEl, timeout) {
    var inputForm = inputEl && inputEl.closest ? inputEl.closest('form') : null;
    var waited = 0;
    while (true) {
      var list = findAll(selector);
      for (var i = 0; i < list.length; i++) {
        if (usableSubmit(list[i], inputForm)) return list[i];
      }
      if (!inputForm) {
        for (var j = 0; j < list.length; j++) {
          if (usableSubmit(list[j], null)) return list[j];
        }
      }
      if (waited >= timeout) {
        // Fallback: if inputForm didn't contain any match, try any visible
        // usable submit button on the page.
        if (inputForm) {
          for (var k = 0; k < list.length; k++) {
            if (usableSubmit(list[k], null)) return list[k];
          }
        }
        return null;
      }
      await wait(200);
      waited += 200;
    }
  }

  async function fill(options) {
    var token = options.token;
    var el = await waitFor(options.input, options.timeout || 15000);
    if (!el) {
      report({ event: 'noInput', token: token });
      return;
    }
    // Chat sites often finish starting up after the box appears and clear
    // it again, so check a moment later and type again if needed.
    for (var attempt = 0; attempt < 4; attempt++) {
      el = find(options.input) || el;
      var rich = type(el, options.text);
      await wait(attempt === 0 ? 450 : 700);
      el = find(options.input) || el;
      if (holds(el, rich, options.text)) {
        report({ event: 'filled', token: token });
        return;
      }
    }
    report({ event: 'fillFailed', token: token });
  }

  // A site still starting up (ChatGPT) may drop the first press and hand the
  // question back: the text stays in the box and the button works again. A
  // question that went through empties the box or opens its own address.
  async function resendIfRefused(options, rich, path) {
    var presses = 0;
    var ready = 0;
    for (var waited = 0; waited < 40000 && presses < 3; waited += 250) {
      await wait(250);
      var el = find(options.input);
      if (!el || location.pathname !== path) return;
      if (!holds(el, rich, options.text)) return;
      var form = el.closest ? el.closest('form') : null;
      var button = findAll(options.submit).filter(function (candidate) {
        return usableSubmit(candidate, form);
      })[0];
      ready = button ? ready + 250 : 0;
      if (ready < 1500) continue;
      button.click();
      presses++;
      ready = 0;
    }
  }

  async function send(options) {
    var token = options.token;
    var el = find(options.input);
    if (!el) {
      report({ event: 'noInput', token: token });
      return;
    }
    var rich = isRich(el);
    if (!holds(el, rich, options.text)) {
      rich = type(el, options.text);
      await wait(300);
    }
    if (options.submit) {
      var button = await waitForSubmit(options.submit, el, 5000);
      if (button) {
        var path = location.pathname;
        button.click();
        report({ event: 'sent', token: token, via: 'button' });
        await resendIfRefused(options, rich, path);
        return;
      }
    }
    el.focus();
    var init = {
      key: 'Enter',
      code: 'Enter',
      keyCode: 13,
      which: 13,
      bubbles: true,
      cancelable: true,
    };
    el.dispatchEvent(new KeyboardEvent('keydown', init));
    el.dispatchEvent(new KeyboardEvent('keypress', init));
    el.dispatchEvent(new KeyboardEvent('keyup', init));
    report({ event: 'sent', token: token, via: 'enter' });
  }

  window.__dictbundChat = { fill: fill, send: send };
})();
// END dictbund chat script
""";

/// The options both page functions take.
Map<String, Object> webDictionaryChatOptions({
  required int token,
  required String text,
  required String inputSelector,
  required String submitSelector,
  required bool richEditor,
}) => {
  "token": token,
  "text": text,
  "input": inputSelector,
  "submit": submitSelector,
  "richEditor": richEditor,
};

/// JavaScript that installs the page script if needed and calls
/// `__dictbundChat.<function>` with [options].
String webDictionaryChatCall(String function, Map<String, Object> options) {
  assert(function == "fill" || function == "send");
  return "$webDictionaryChatScript\n"
      "window.__dictbundChat.$function(${jsonEncode(options)});\n"
      "true;";
}
