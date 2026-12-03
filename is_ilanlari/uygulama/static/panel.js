const sekme = document.body.dataset.durum;
const SEKME_DURUMLARI = {
  aktif: ["yeni", "kaydedildi"],
  takip: ["basvuruldu", "gorusme", "teklif", "olumsuz"],
  kaydedildi: ["kaydedildi"],
  gizlendi: ["gizlendi"],
};

async function gonder(url, veri) {
  const r = await fetch(url, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(veri),
  });
  if (!r.ok) throw new Error(r.status);
  return r.json();
}

function sayilariYaz(sayi) {
  document.querySelectorAll("[data-sayi]").forEach((el) => {
    el.textContent = sayi[el.dataset.sayi] ?? 0;
  });
}

async function durumYap(kart, durum) {
  const { sayi } = await gonder(`/ilan/${encodeURIComponent(kart.dataset.id)}/durum`, { durum });
  sayilariYaz(sayi);
  const kalir = !SEKME_DURUMLARI[sekme] || SEKME_DURUMLARI[sekme].includes(durum);
  if (!kalir) {
    kart.classList.add("gidiyor");
    setTimeout(() => kart.remove(), 200);
  } else {
    location.reload();
  }
}

document.getElementById("liste").addEventListener("click", (e) => {
  const kart = e.target.closest(".ilan");
  if (!kart) return;
  if (e.target.closest(".basvur")) {
    // İlan yeni sekmede açılır; dönünce onay sorulur.
    kart.querySelector(".onay").hidden = false;
    return;
  }
  if (e.target.closest(".onay-kapat")) {
    kart.querySelector(".onay").hidden = true;
    return;
  }
  const btn = e.target.closest("[data-durum-yap]");
  if (btn) durumYap(kart, btn.dataset.durumYap).catch(() => alert("Kaydedilemedi"));
});

document.getElementById("liste").addEventListener("change", (e) => {
  const kart = e.target.closest(".ilan");
  if (e.target.matches(".asama")) {
    gonder(`/ilan/${encodeURIComponent(kart.dataset.id)}/durum`, { durum: e.target.value })
      .then(({ sayi }) => {
        sayilariYaz(sayi);
        kart.className = `ilan durum-${e.target.value}`;
      });
  } else if (e.target.matches(".not")) {
    gonder(`/ilan/${encodeURIComponent(kart.dataset.id)}/not`, { notu: e.target.value });
  }
});

// Tarama
const taraBtn = document.getElementById("tara");
const bilgi = document.getElementById("tarama-bilgi");

async function taramaIzle() {
  const d = await (await fetch("/tara/durum")).json();
  if (d.calisiyor) {
    taraBtn.disabled = true;
    taraBtn.textContent = "Taranıyor…";
    bilgi.textContent = d.mesaj;
    setTimeout(taramaIzle, 1500);
    return d;
  }
  if (taraBtn.disabled) location.reload();
  return d;
}

taraBtn.addEventListener("click", async () => {
  taraBtn.disabled = true;
  await gonder("/tara", {});
  taramaIzle();
});

taramaIzle();
