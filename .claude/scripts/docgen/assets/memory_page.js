// Copies a ready line. Everything on this page is written by the script that built it; nothing here reads or draws data.
document.addEventListener("click", function (event) {
  "use strict";
  var button = event.target.closest && event.target.closest("button.copy");
  if (!button) { return; }
  var code = button.parentNode.querySelector("code");
  function say(text) {
    button.textContent = text;
    setTimeout(function () { button.textContent = "Copy"; }, 2500);
  }
  function select() {      // the browser refused: the person copies the marked text
    var range = document.createRange(), selection = window.getSelection();
    range.selectNodeContents(code);
    selection.removeAllRanges();
    selection.addRange(range);
    say("Marked");
  }
  try {
    navigator.clipboard.writeText(code.textContent).then(function () { say("Copied"); }, select);
  } catch (e) { select(); }
});
