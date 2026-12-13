const plate = document.querySelector(".plate");
const readout = document.querySelector(".readout");
const copyStatus = document.getElementById("copy-status");

const passButtons = document.querySelectorAll(".passes button");
const relLinks = document.querySelectorAll(".rel-link");

function note() {
  return document.querySelector('.passes button[aria-pressed="true"]').dataset.note;
}

for (const button of passButtons) {
  button.addEventListener("click", () => {
    plate.dataset.pass = button.dataset.pass;
    for (const other of passButtons) {
      other.setAttribute("aria-pressed", String(other === button));
    }
    for (const link of relLinks) {
      link.tabIndex = button.dataset.pass === "structure" ? -1 : 0;
    }
    readout.textContent = note();
  });
}

function show(link) {
  const { source, verb, target, context } = link.dataset;
  readout.replaceChildren();
  const strong = (text) => {
    const b = document.createElement("b");
    b.textContent = text;
    return b;
  };
  readout.append(strong(source), ` ${verb} `, strong(target));
  readout.append(context ? `, under ${context}.` : ".");
}

function reset() {
  readout.textContent = note();
}

const faded = () => plate.dataset.pass === "structure";

for (const link of relLinks) {
  link.addEventListener("pointerenter", () => {
    if (!faded()) show(link);
  });
  link.addEventListener("click", () => {
    if (!faded()) show(link);
  });
  link.addEventListener("focus", () => show(link));
  link.addEventListener("pointerleave", (event) => {
    if (event.pointerType === "mouse" && document.activeElement !== link) reset();
  });
  link.addEventListener("blur", reset);
}

for (const button of document.querySelectorAll(".copy")) {
  button.addEventListener("click", async () => {
    try {
      await navigator.clipboard.writeText(button.dataset.copy);
    } catch {
      const code = button.parentElement.querySelector("code");
      const range = document.createRange();
      range.selectNodeContents(code);
      getSelection().removeAllRanges();
      getSelection().addRange(range);
      copyStatus.textContent = "Selected. Press Command-C to copy.";
      return;
    }
    button.classList.add("is-done");
    copyStatus.textContent = "Copied to the clipboard.";
    setTimeout(() => {
      button.classList.remove("is-done");
      copyStatus.textContent = "";
    }, 1800);
  });
}

const plateScroll = document.querySelector(".plate-scroll");
if (plateScroll.scrollWidth > plateScroll.clientWidth) {
  const origin = plateScroll.getBoundingClientRect().left;
  const sourceSide = Math.min(...[...relLinks].map((link) => link.getBoundingClientRect().left));
  plateScroll.scrollLeft = sourceSide - origin - plateScroll.clientWidth * 0.3;
}

const topline = document.querySelector(".topline");
const markStuck = () => topline.classList.toggle("is-stuck", scrollY > 4);
addEventListener("scroll", markStuck, { passive: true });
markStuck();
