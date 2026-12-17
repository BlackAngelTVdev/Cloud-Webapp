#!/usr/bin/env bash
# =============================================================================
# generer_rapport_docx.sh
#
# But      : Convertit le rapport Markdown (README.md) en document Word (.docx)
#            mis en page comme un rapport d'entreprise.
# Sortie   : Doc/Rapport_Cloud-Webapp.docx
# Dépend.  : Python 3 uniquement (bibliothèque standard, aucun paquet à installer)
#
# Usage    : ./generer_rapport_docx.sh
#            ./generer_rapport_docx.sh --source README.md --sortie Doc/Rapport_Cloud-Webapp.docx
#            ./generer_rapport_docx.sh --aide
#
# Le script construit directement le fichier .docx (archive ZIP contenant des
# fichiers XML Word). Aucun outil externe (Pandoc, LibreOffice) n'est nécessaire.
#
# Schémas Mermaid : convertis en images PNG si un moteur de rendu est présent
# (commande mmdc, ou Node.js + Playwright + Chromium + mermaid.js). Sinon, ils
# sont insérés sous forme de blocs de code source : le script ne s'arrête pas.
# mermaid.min.js est téléchargé une seule fois dans ~/.cache/rapport-docx/.
# =============================================================================

set -euo pipefail

# -----------------------------------------------------------------------------
# 1. Repérage des dossiers et des fichiers par défaut
# -----------------------------------------------------------------------------
# Dossier du script = racine du projet
RACINE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOURCE="$RACINE/README.md"
SORTIE="$RACINE/Doc/Rapport_Cloud-Webapp.docx"

# -----------------------------------------------------------------------------
# 2. Aide en ligne de commande
# -----------------------------------------------------------------------------
afficher_aide() {
  cat <<'EOF'
Nom : generer_rapport_docx.sh

Description :
  Transforme README.md en rapport Word professionnel (.docx).
  Le fichier produit est Doc/Rapport_Cloud-Webapp.docx.

Options :
  --source FICHIER   Fichier Markdown à convertir (défaut : README.md).
  --sortie FICHIER   Fichier Word à créer (défaut : Doc/Rapport_Cloud-Webapp.docx).
  -h, --aide         Affiche cette aide.

Exemples :
  ./generer_rapport_docx.sh
  ./generer_rapport_docx.sh --sortie Doc/mon_rapport.docx

Prérequis :
  Python 3 (seule dépendance, bibliothèque standard).

Schémas Mermaid :
  Ils sont convertis en images PNG si la commande mmdc (Mermaid CLI) existe,
  ou si Node.js, Playwright, Chromium et mermaid.js sont disponibles.
  Sinon, ils restent affichés sous forme de blocs de code source.
  Sans mmdc, mermaid.js est téléchargé au premier lancement dans
  ~/.cache/rapport-docx/ (connexion Internet nécessaire une seule fois).

Remarque :
  La table des matières est un champ Word : elle se met à jour
  automatiquement à l'ouverture dans Word.
EOF
}

# -----------------------------------------------------------------------------
# 3. Lecture des options
# -----------------------------------------------------------------------------
while [[ $# -gt 0 ]]; do
  case "$1" in
    --source)
      [[ $# -ge 2 ]] || { echo "Erreur : --source attend un chemin de fichier." >&2; exit 1; }
      SOURCE="$2"
      shift 2
      ;;
    --sortie)
      [[ $# -ge 2 ]] || { echo "Erreur : --sortie attend un chemin de fichier." >&2; exit 1; }
      SORTIE="$2"
      shift 2
      ;;
    -h|--aide)
      afficher_aide
      exit 0
      ;;
    *)
      echo "Erreur : option inconnue : $1" >&2
      echo "Utilisez --aide pour voir les options." >&2
      exit 1
      ;;
  esac
done

# -----------------------------------------------------------------------------
# 4. Vérifications avant conversion
# -----------------------------------------------------------------------------
# Python 3 est la seule dépendance du script.
if ! command -v python3 >/dev/null 2>&1; then
  echo "Erreur : Python 3 est introuvable. Installez Python 3 puis relancez le script." >&2
  exit 1
fi

if [[ ! -f "$SOURCE" ]]; then
  echo "Erreur : fichier source introuvable : $SOURCE" >&2
  exit 1
fi

# Créer le dossier de sortie s'il n'existe pas (ex. dossier Doc).
mkdir -p "$(dirname "$SORTIE")"

echo "Conversion du rapport :"
echo "  Source : $SOURCE"
echo "  Sortie : $SORTIE"

# -----------------------------------------------------------------------------
# 4 bis. Préparation des schémas Mermaid
# -----------------------------------------------------------------------------
# Dossier temporaire pour les sources .mmd et les images PNG rendues.
TRAVAIL="$(mktemp -d)"
nettoyer_travail() { rm -rf "$TRAVAIL"; }
trap nettoyer_travail EXIT INT TERM

# Extraction des blocs ```mermaid du rapport dans $TRAVAIL/mermaid_001.mmd ...
NB_MERMAID="$(python3 - "$SOURCE" "$TRAVAIL" <<'PYEXT'
import os
import re
import sys

source, dest = sys.argv[1], sys.argv[2]
texte = open(source, encoding="utf-8").read()
blocs = re.findall(r"```mermaid[^\n]*\n(.*?)```", texte, flags=re.S)
for i, bloc in enumerate(blocs, 1):
    chemin = os.path.join(dest, f"mermaid_{i:03d}.mmd")
    with open(chemin, "w", encoding="utf-8") as fh:
        fh.write(bloc)
print(len(blocs))
PYEXT
)"

# Cherche le module Node.js Playwright (projet, global, cache npx).
trouver_playwright() {
  local cand
  for cand in \
    "$RACINE/node_modules/playwright" \
    "$RACINE/node_modules/playwright-core" \
    "$(npm root -g 2>/dev/null)/playwright" \
    "$(npm root -g 2>/dev/null)/playwright-core" \
    "$HOME"/.npm/_npx/*/node_modules/playwright \
    "$HOME"/.npm/_npx/*/node_modules/playwright-core; do
    if [[ -f "$cand/package.json" ]]; then
      echo "$cand"
      return 0
    fi
  done
  return 1
}

# Cherche un navigateur Chromium compatible (variable d'environnement, PATH, cache).
trouver_chrome() {
  local cand nom
  for nom in CHROME_PATH PUPPETEER_EXECUTABLE_PATH CHROME_BIN; do
    cand="${!nom:-}"
    if [[ -n "$cand" && -x "$cand" ]]; then
      echo "$cand"
      return 0
    fi
  done
  for nom in chromium chromium-browser google-chrome google-chrome-stable chrome-headless-shell; do
    if command -v "$nom" >/dev/null 2>&1; then
      command -v "$nom"
      return 0
    fi
  done
  shopt -s nullglob
  for cand in \
    "$HOME"/.cache/ms-playwright/chromium_headless_shell-*/chrome-headless-shell-linux64/chrome-headless-shell \
    "$HOME"/.cache/ms-playwright/chromium-*/chrome-linux*/chrome \
    "$HOME"/.cache/puppeteer/chrome-headless-shell/*/chrome-headless-shell-linux64/chrome-headless-shell \
    "$HOME"/.cache/puppeteer/chrome/*/chrome-linux64/chrome; do
    if [[ -x "$cand" ]]; then
      shopt -u nullglob
      echo "$cand"
      return 0
    fi
  done
  shopt -u nullglob
  return 1
}

# Cherche mermaid.min.js : node_modules, cache local, sinon téléchargement unique.
trouver_mermaid_js() {
  local cache="$HOME/.cache/rapport-docx/mermaid.min.js" cand
  for cand in "$RACINE/node_modules/mermaid/dist/mermaid.min.js" "$cache"; do
    if [[ -s "$cand" ]]; then
      echo "$cand"
      return 0
    fi
  done
  mkdir -p "$(dirname "$cache")" 2>/dev/null || return 1
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL --max-time 60 -o "$cache" \
      "https://cdn.jsdelivr.net/npm/mermaid@11/dist/mermaid.min.js" 2>/dev/null || true
  elif command -v wget >/dev/null 2>&1; then
    wget -q --timeout=60 -O "$cache" \
      "https://cdn.jsdelivr.net/npm/mermaid@11/dist/mermaid.min.js" 2>/dev/null || true
  fi
  if [[ -s "$cache" ]]; then
    echo "$cache"
    return 0
  fi
  rm -f "$cache"
  return 1
}

if [[ "$NB_MERMAID" -gt 0 ]]; then
  echo "  Schémas Mermaid : ${NB_MERMAID} à convertir en image"
  if command -v mmdc >/dev/null 2>&1; then
    # Cas 1 : Mermaid CLI déjà installé (commande mmdc).
    for f in "$TRAVAIL"/mermaid_*.mmd; do
      out="${f%.mmd}.png"
      mmdc -i "$f" -o "$out" -b white -s 2 -w 1500 >/dev/null 2>&1 || rm -f "$out"
    done
  else
    # Cas 2 : rendu avec Node.js + Playwright + Chromium + mermaid.js.
    PW_MODULE="$(trouver_playwright || true)"
    CHROME_BIN="$(trouver_chrome || true)"
    MERMAID_JS="$(trouver_mermaid_js || true)"
    if command -v node >/dev/null 2>&1 && \
       [[ -n "$PW_MODULE" && -n "$CHROME_BIN" && -n "$MERMAID_JS" ]]; then
      cat > "$TRAVAIL/rendre_mermaid.js" <<'JSEOF'
// Rend chaque schéma Mermaid en PNG avec Chromium sans interface visible.
const fs = require('fs');
const pw = require(process.argv[2]);
const mermaidJs = fs.readFileSync(process.argv[3], 'utf8');
const chrome = process.argv[4];
const pairs = process.argv.slice(5);
function esc(s) {
  return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
}
(async () => {
  const browser = await pw.chromium.launch({
    executablePath: chrome,
    args: ['--no-sandbox', '--disable-setuid-sandbox', '--disable-dev-shm-usage']
  });
  let ok = 0;
  for (let i = 0; i < pairs.length; i += 2) {
    const src = fs.readFileSync(pairs[i], 'utf8');
    const page = await browser.newPage({
      viewport: { width: 1800, height: 1200 }, deviceScaleFactor: 2
    });
    try {
      await page.setContent(
        '<!DOCTYPE html><html><head><meta charset="utf-8"><style>' +
        'html,body{margin:0;padding:0;background:#fff}' +
        '#c{display:inline-block;padding:24px;background:#fff}</style></head>' +
        '<body><div id="c"><pre class="mermaid">' + esc(src) + '</pre></div></body></html>'
      );
      await page.addScriptTag({ content: mermaidJs });
      await page.evaluate(async () => {
        mermaid.initialize({
          startOnLoad: false, securityLevel: 'strict', theme: 'base',
          themeVariables: {
            fontFamily: 'Calibri, Arial, sans-serif', fontSize: '17px',
            primaryColor: '#EAF2FB', primaryBorderColor: '#2E75B6',
            primaryTextColor: '#1F3864', secondaryColor: '#F2F5F9',
            secondaryBorderColor: '#8EA9C1', tertiaryColor: '#F7F9FC',
            lineColor: '#4A6785', textColor: '#1F3864',
            noteBkgColor: '#FFF8E1', noteBorderColor: '#D6B656',
            actorBkg: '#EAF2FB', actorBorder: '#2E75B6', actorTextColor: '#1F3864',
            signalColor: '#2E75B6', signalTextColor: '#262626',
            labelBoxBkgColor: '#EAF2FB', labelBoxBorderColor: '#2E75B6',
            labelTextColor: '#1F3864', loopTextColor: '#1F3864',
            activationBkgColor: '#DCE8F5', activationBorderColor: '#2E75B6',
            attributeBackgroundColorOdd: '#FFFFFF',
            attributeBackgroundColorEven: '#F2F5F9'
          },
          flowchart: { useMaxWidth: false, htmlLabels: true, curve: 'basis' },
          sequence: { useMaxWidth: false, mirrorActors: false, actorMargin: 55, messageMargin: 36 },
          er: { useMaxWidth: false }
        });
        await mermaid.run({ querySelector: '.mermaid' });
      });
      const el = await page.$('#c');
      await el.screenshot({ path: pairs[i + 1] });
      ok++;
    } catch (e) {
      console.error('Avertissement : rendu Mermaid échoué : ' + (e && e.message ? e.message : e));
    }
    await page.close();
  }
  await browser.close();
  process.exit(ok === pairs.length / 2 ? 0 : 1);
})().catch(e => {
  console.error(e && e.stack ? e.stack : e);
  process.exit(1);
});
JSEOF
      args=()
      for f in "$TRAVAIL"/mermaid_*.mmd; do
        args+=("$f" "${f%.mmd}.png")
      done
      node "$TRAVAIL/rendre_mermaid.js" \
        "$PW_MODULE" "$MERMAID_JS" "$CHROME_BIN" "${args[@]}" >/dev/null || true
    else
      echo "  Avertissement : aucun moteur Mermaid disponible (mmdc ou Playwright + Chromium)."
      echo "                  Les schémas restent en blocs de code source."
    fi
  fi
fi

# -----------------------------------------------------------------------------
# 5. Conversion Markdown -> DOCX (code Python intégré, sans dépendance externe)
# -----------------------------------------------------------------------------
python3 - "$RACINE" "$SOURCE" "$SORTIE" "$TRAVAIL" <<'PYCODE'
import os
import re
import sys
import zipfile
import datetime
from xml.sax.saxutils import escape

RACINE, SOURCE, SORTIE, TRAVAIL = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]

# -----------------------------------------------------------------------------
# Couleurs et polices du thème (style rapport d'entreprise)
# -----------------------------------------------------------------------------
NAVY = "1F3864"       # Bleu marine : titres
ACCENT = "2E75B6"     # Bleu accent : filets, labels
TEXT = "262626"       # Gris très foncé : texte courant
MUTED = "595959"      # Gris : légendes, en-têtes
CODE_BG = "F4F6F8"    # Fond des blocs de code
CODE_BORDER = "D0D7DE"
FONT = "Calibri"
MONO = "Consolas"


def esc(s):
    """Échappe le texte pour XML."""
    return escape(s)


def att(s):
    """Échappe le texte pour un attribut XML."""
    return escape(s, {'"': "&quot;"})


# -----------------------------------------------------------------------------
# État global de la conversion
# -----------------------------------------------------------------------------
external_links = {}        # url -> rId
images = []                # liste de (rId, nom_fichier, données binaires)
bookmark_id = 0            # compteur d'identifiants de signets Word
drawing_id = 0             # compteur d'identifiants d'images Word
slug_map = {}              # ancre Markdown -> nom de signet Word
TOC_ENTRIES = []           # entrées de la table des matières
CURRENT_CHAPTER = ""       # chapitre en cours (légende des schémas Mermaid)
mermaid_rendered = 0       # nombre de schémas Mermaid rendus en image
mermaid_code = 0           # nombre de schémas Mermaid laissés en code source


def new_external_rel(url):
    """Crée (une seule fois) une relation externe pour un lien http(s)."""
    if url not in external_links:
        external_links[url] = f"rIdH{len(external_links) + 1}"
    return external_links[url]


def next_bookmark():
    global bookmark_id
    bookmark_id += 1
    return bookmark_id


def next_drawing():
    global drawing_id
    drawing_id += 1
    return drawing_id


# -----------------------------------------------------------------------------
# Construction des runs et des paragraphes (formatage en ligne)
# -----------------------------------------------------------------------------
def rpr_xml(bold=False, italic=False, code=False, size=None, color=None,
            underline=False, spacing=None):
    """Retourne le bloc <w:rPr> avec les propriétés demandées."""
    p = []
    if code:
        p.append(f'<w:rFonts w:ascii="{MONO}" w:hAnsi="{MONO}" w:cs="{MONO}"/>')
    if bold:
        p.append("<w:b/><w:bCs/>")
    if italic:
        p.append("<w:i/><w:iCs/>")
    if color:
        p.append(f'<w:color w:val="{color}"/>')
    if spacing:
        p.append(f'<w:spacing w:val="{spacing}"/>')
    if size:
        p.append(f'<w:sz w:val="{size}"/><w:szCs w:val="{size}"/>')
    if underline:
        p.append('<w:u w:val="single"/>')
    if code:
        p.append('<w:shd w:val="clear" w:color="auto" w:fill="F2F2F2"/>')
    if not p:
        return ""
    return "<w:rPr>" + "".join(p) + "</w:rPr>"


def make_run(text, bold=False, italic=False, code=False, size=None,
             color=None, underline=False, spacing=None, mono=None):
    """Crée un run Word avec le texte échappé."""
    font_override = None
    if mono:
        font_override = mono
    props = rpr_xml(bold=bold, italic=italic, code=code, size=size,
                    color=color, underline=underline, spacing=spacing)
    if font_override:
        # Remplace la police par celle demandée (ex. Consolas pour le code).
        props = props.replace(
            f'w:ascii="{MONO}" w:hAnsi="{MONO}" w:cs="{MONO}"',
            f'w:ascii="{font_override}" w:hAnsi="{font_override}" w:cs="{font_override}"'
        ) if props else (
            f'<w:rPr><w:rFonts w:ascii="{font_override}" w:hAnsi="{font_override}" w:cs="{font_override}"/></w:rPr>'
        )
    return f'<w:r>{props}<w:t xml:space="preserve">{esc(text)}</w:t></w:r>'


INLINE_RE = re.compile(r'\*\*(.+?)\*\*|`([^`]+)`|\[([^\]]+)\]\(([^)]+)\)')


def link_xml(label, url):
    """Construit un lien interne (signet) ou externe (http/https/mailto)."""
    url = url.strip()
    if url.startswith(("http://", "https://", "mailto:")):
        rid = new_external_rel(url)
        return (
            f'<w:hyperlink r:id="{rid}" w:history="1">'
            + make_run(label, color="0563C1", underline=True)
            + "</w:hyperlink>"
        )
    # Lien interne : ancre #section ou chemin contenant #ancre
    anchor = None
    if url.startswith("#"):
        anchor = url[1:]
    elif "#" in url:
        anchor = url.split("#", 1)[1]
    if anchor and anchor in slug_map:
        bm = slug_map[anchor]
        return (
            f'<w:hyperlink w:anchor="{bm}" w:history="1">'
            + make_run(label, color=NAVY, underline=True)
            + "</w:hyperlink>"
        )
    if anchor:
        # Ancre inconnue : texte simple coloré.
        return make_run(label, color=ACCENT, bold=True)
    return make_run(label)


def inline_xml(text, bold=False):
    """Convertit le Markdown en ligne (**gras**, `code`, [lien](url))."""
    out = []
    pos = 0
    for m in INLINE_RE.finditer(text):
        if m.start() > pos:
            out.append(make_run(text[pos:m.start()], bold=bold))
        if m.group(1) is not None:
            # Gras : on gère aussi le code et les liens à l'intérieur.
            out.append(inline_xml(m.group(1), bold=True))
        elif m.group(2) is not None:
            out.append(make_run(m.group(2), bold=bold, code=True, size=18))
        else:
            out.append(link_xml(m.group(3), m.group(4)))
        pos = m.end()
    if pos < len(text):
        out.append(make_run(text[pos:], bold=bold))
    return "".join(out)


def plain_text(s):
    """Enlève le Markdown en ligne pour les titres de la table des matières."""
    s = re.sub(r'\*\*(.+?)\*\*', r'\1', s)
    s = re.sub(r'`([^`]+)`', r'\1', s)
    s = re.sub(r'\[([^\]]+)\]\(([^)]+)\)', r'\1', s)
    return s.strip()


def paragraph(runs, ppr=""):
    return f"<w:p>{('<w:pPr>' + ppr + '</w:pPr>') if ppr else ''}{runs}</w:p>"


# -----------------------------------------------------------------------------
# Titres et table des matières
# -----------------------------------------------------------------------------
def heading_para(level, text, bookmark=None):
    style = {1: "Heading1", 2: "Heading2", 3: "Heading3"}.get(level, "Heading3")
    runs = inline_xml(text)
    content = runs
    if bookmark:
        bid = next_bookmark()
        content = (
            f'<w:bookmarkStart w:id="{bid}" w:name="{bookmark}"/>'
            + runs
            + f'<w:bookmarkEnd w:id="{bid}"/>'
        )
    return f'<w:p><w:pPr><w:pStyle w:val="{style}"/></w:pPr>{content}</w:p>'


def toc_para(text):
    """Titre « Table des matières » (style TOCHeading, exclu de la table)."""
    return (
        '<w:p><w:pPr><w:pStyle w:val="TOCHeading"/></w:pPr>'
        + make_run(text)
        + "</w:p>"
    )


def toc_field_xml(entries):
    """Champ Word TOC avec contenu en cache (liens cliquables, sans numéros).

    Word actualise ce champ à l'ouverture (option updateFields) et ajoute
    les numéros de page réels. Dans un lecteur qui n'actualise pas les champs,
    la liste des titres reste lisible et cliquable.
    """
    if not entries:
        return (
            '<w:p><w:pPr><w:pStyle w:val="TOC1"/></w:pPr>'
            '<w:r><w:fldChar w:fldCharType="begin" w:dirty="true"/></w:r>'
            '<w:r><w:instrText xml:space="preserve"> TOC \\o "1-2" \\h \\z \\u </w:instrText></w:r>'
            '<w:r><w:fldChar w:fldCharType="separate"/></w:r>'
            '<w:r><w:fldChar w:fldCharType="end"/></w:r></w:p>'
        )
    paras = []
    for idx, (text, lvl, bm) in enumerate(entries):
        style = "TOC1" if lvl <= 1 else "TOC2"
        runs = ""
        if idx == 0:
            runs += (
                '<w:r><w:fldChar w:fldCharType="begin" w:dirty="true"/></w:r>'
                '<w:r><w:instrText xml:space="preserve"> TOC \\o "1-2" \\h \\z \\u </w:instrText></w:r>'
                '<w:r><w:fldChar w:fldCharType="separate"/></w:r>'
            )
        runs += (
            f'<w:hyperlink w:anchor="{bm}" w:history="1">'
            + make_run(text)
            + "</w:hyperlink>"
        )
        if idx == len(entries) - 1:
            runs += '<w:r><w:fldChar w:fldCharType="end"/></w:r>'
        paras.append(f'<w:p><w:pPr><w:pStyle w:val="{style}"/></w:pPr>{runs}</w:p>')
    return "".join(paras)


# -----------------------------------------------------------------------------
# Page de garde
# -----------------------------------------------------------------------------
def cover_meta_table(rows):
    rows_xml = []
    for label, value in rows:
        rows_xml.append(
            "<w:tr>"
            "<w:tc><w:tcPr>"
            '<w:tcW w:w="2300" w:type="dxa"/>'
            '<w:shd w:val="clear" w:color="auto" w:fill="F2F5F9"/>'
            '<w:vAlign w:val="center"/>'
            "</w:tcPr>"
            '<w:p><w:pPr><w:spacing w:before="70" w:after="70" w:line="240" w:lineRule="auto"/></w:pPr>'
            + make_run(label, bold=True, color=NAVY, size=19)
            + "</w:p></w:tc>"
            "<w:tc><w:tcPr>"
            '<w:tcW w:w="6726" w:type="dxa"/>'
            '<w:vAlign w:val="center"/>'
            "</w:tcPr>"
            '<w:p><w:pPr><w:spacing w:before="70" w:after="70" w:line="240" w:lineRule="auto"/></w:pPr>'
            + make_run(value, color=TEXT, size=20)
            + "</w:p></w:tc>"
            "</w:tr>"
        )
    return (
        "<w:tbl><w:tblPr>"
        '<w:tblW w:w="9026" w:type="dxa"/>'
        "<w:tblBorders>"
        '<w:top w:val="none" w:sz="0" w:space="0" w:color="auto"/>'
        '<w:left w:val="none" w:sz="0" w:space="0" w:color="auto"/>'
        '<w:bottom w:val="single" w:sz="8" w:space="0" w:color="2E75B6"/>'
        '<w:right w:val="none" w:sz="0" w:space="0" w:color="auto"/>'
        '<w:insideH w:val="single" w:sz="4" w:space="0" w:color="D9D9D9"/>'
        '<w:insideV w:val="none" w:sz="0" w:space="0" w:color="auto"/>'
        "</w:tblBorders>"
        "<w:tblCellMar>"
        '<w:top w:w="60" w:type="dxa"/><w:left w:w="120" w:type="dxa"/>'
        '<w:bottom w:w="60" w:type="dxa"/><w:right w:w="120" w:type="dxa"/>'
        "</w:tblCellMar>"
        "</w:tblPr>"
        '<w:tblGrid><w:gridCol w:w="2300"/><w:gridCol w:w="6726"/></w:tblGrid>'
        + "".join(rows_xml)
        + "</w:tbl>"
    )


def build_cover():
    mois = ["janvier", "février", "mars", "avril", "mai", "juin",
            "juillet", "août", "septembre", "octobre", "novembre", "décembre"]
    today = datetime.date.today()
    date_fr = f"{today.day} {mois[today.month - 1]} {today.year}"

    parts = []
    # En-tête institutionnel
    parts.append(paragraph(
        make_run("ETML — ÉCOLE TECHNIQUE ET DES MÉTIERS DE LAUSANNE",
                 bold=True, color=MUTED, size=18, spacing=30),
        '<w:spacing w:before="200" w:after="0" w:line="240" w:lineRule="auto"/>'
    ))
    # Espace vertical pour centrer le bloc titre
    parts.append(paragraph("", '<w:spacing w:before="1600" w:after="0" w:line="240" w:lineRule="auto"/>'))
    # Surtitre
    parts.append(paragraph(
        make_run("RAPPORT DE PROJET", bold=True, color=ACCENT, size=24, spacing=60),
        '<w:spacing w:before="0" w:after="120" w:line="240" w:lineRule="auto"/>'
    ))
    # Titre principal
    parts.append(paragraph(
        make_run("Cloud-Webapp", bold=True, color=NAVY, size=76),
        '<w:spacing w:before="0" w:after="80" w:line="240" w:lineRule="auto"/>'
    ))
    # Sous-titre
    parts.append(paragraph(
        make_run("Je donne, je prête", color=MUTED, size=40),
        '<w:spacing w:before="0" w:after="120" w:line="240" w:lineRule="auto"/>'
    ))
    # Filet de séparation
    parts.append(paragraph(
        "",
        '<w:spacing w:before="0" w:after="260" w:line="240" w:lineRule="auto"/>'
        '<w:pBdr><w:bottom w:val="single" w:sz="18" w:space="1" w:color="2E75B6"/></w:pBdr>'
    ))
    # Description
    parts.append(paragraph(
        make_run("Migration de l'application web vers une offre PaaS Azure : "
                 "App Service, Function App serverless et déploiement automatisé "
                 "avec GitHub Actions.",
                 color=TEXT, size=24),
        '<w:spacing w:before="0" w:after="0" w:line="300" w:lineRule="auto"/>'
    ))
    # Espace avant le tableau
    parts.append(paragraph("", '<w:spacing w:before="1200" w:after="0" w:line="240" w:lineRule="auto"/>'))
    # Tableau des informations du rapport
    parts.append(cover_meta_table([
        ("Projet", "Cloud-Webapp — Je donne, je prête"),
        ("Auteurs", "Gianmarco Ruberti et Damien Rochat"),
        ("Établissement", "ETML — École technique et des métiers de Lausanne"),
        ("Module", "Déploiement cloud — Azure PaaS"),
        ("Date", date_fr),
        ("Version", "1.0"),
    ]))
    return "".join(parts)


# -----------------------------------------------------------------------------
# Blocs de code et schémas Mermaid
# -----------------------------------------------------------------------------
def label_para(text):
    return (
        '<w:p><w:pPr><w:pStyle w:val="Label"/></w:pPr>'
        + make_run(text)
        + "</w:p>"
    )


def code_para(content):
    """Bloc de code : un paragraphe encadré, lignes séparées par des sauts."""
    lines = content.replace("\t", "    ").split("\n")
    runs = []
    for idx, line in enumerate(lines):
        if idx > 0:
            runs.append("<w:r><w:br/></w:r>")
        if line != "":
            runs.append(
                '<w:r><w:rPr>'
                f'<w:rFonts w:ascii="{MONO}" w:hAnsi="{MONO}" w:cs="{MONO}"/>'
                '<w:sz w:val="16"/><w:szCs w:val="16"/>'
                '<w:color w:val="1F2328"/>'
                "</w:rPr>"
                f'<w:t xml:space="preserve">{esc(line)}</w:t></w:r>'
            )
    if not runs:
        runs.append("")
    return '<w:p><w:pPr><w:pStyle w:val="Code"/></w:pPr>' + "".join(runs) + "</w:p>"


# -----------------------------------------------------------------------------
# Images
# -----------------------------------------------------------------------------
def resolve_image(rel):
    """Cherche l'image à la racine, puis dans Doc/."""
    rel = rel.strip().strip("<>").strip().replace("\\", "/")
    base = os.path.dirname(SOURCE)
    for cand in (
        os.path.join(base, rel),
        os.path.join(base, "Doc", rel),
        os.path.join(RACINE, rel),
        os.path.join(RACINE, "Doc", rel),
    ):
        if os.path.isfile(cand):
            return cand
    return None


def image_size(data, ext):
    """Lit les dimensions (pixels) d'une image PNG, JPEG ou GIF."""
    try:
        if data[:8] == b"\x89PNG\r\n\x1a\n":
            w = int.from_bytes(data[16:20], "big")
            h = int.from_bytes(data[20:24], "big")
            return w, h
        if ext in ("jpg", "jpeg") and data[:2] == b"\xff\xd8":
            i = 2
            n = len(data)
            while i < n - 9:
                if data[i] != 0xFF:
                    i += 1
                    continue
                while i < n and data[i] == 0xFF:
                    i += 1
                if i >= n:
                    break
                marker = data[i]
                i += 1
                if marker in (0xD8, 0xD9) or 0xD0 <= marker <= 0xD7:
                    continue
                seg_len = int.from_bytes(data[i:i + 2], "big")
                if marker in (0xC0, 0xC1, 0xC2, 0xC3):
                    h = int.from_bytes(data[i + 3:i + 5], "big")
                    w = int.from_bytes(data[i + 5:i + 7], "big")
                    return w, h
                i += seg_len
        if data[:6] in (b"GIF87a", b"GIF89a"):
            w = int.from_bytes(data[6:8], "little")
            h = int.from_bytes(data[8:10], "little")
            return w, h
    except Exception:
        pass
    return 1200, 800


def register_image(data, ext):
    idx = len(images) + 1
    rid = f"rIdImg{idx}"
    name = f"image{idx}.{ext}"
    images.append((rid, name, data))
    return rid, name


def image_block(alt, rel_path):
    resolved = resolve_image(rel_path)
    if not resolved:
        return paragraph(
            make_run(f"[Image introuvable : {rel_path}]", italic=True, color="C00000", size=18),
            '<w:jc w:val="center"/>'
        )
    with open(resolved, "rb") as fh:
        data = fh.read()
    ext = os.path.splitext(resolved)[1].lower().lstrip(".")
    if ext in ("jpg", "jpeg"):
        ext = "jpeg"
    elif ext not in ("png", "gif"):
        ext = "png"
    w, h = image_size(data, ext)
    if w <= 0 or h <= 0:
        w, h = 1200, 800

    # Dimensions en EMU (1 pixel à 96 dpi = 9525 EMU)
    cx = w * 9525
    cy = h * 9525
    max_w = int(15.6 * 360000)   # largeur utile de la page (cm -> EMU)
    max_h = int(19.5 * 360000)   # hauteur maximale pour garder la légende
    scale = min(1.0, max_w / cx, max_h / cy)
    cx = int(cx * scale)
    cy = int(cy * scale)

    rid, name = register_image(data, ext)
    did = next_drawing()

    caption = (alt or "").strip()
    if not caption or caption.lower() == "alt text":
        caption = os.path.splitext(os.path.basename(resolved))[0]

    drawing = (
        "<w:r><w:drawing>"
        '<wp:inline distT="0" distB="0" distL="0" distR="0">'
        f'<wp:extent cx="{cx}" cy="{cy}"/>'
        '<wp:effectExtent l="0" t="0" r="0" b="0"/>'
        f'<wp:docPr id="{did}" name="Image {did}" descr="{att(caption)}"/>'
        '<wp:cNvGraphicFramePr><a:graphicFrameLocks noChangeAspect="1"/></wp:cNvGraphicFramePr>'
        '<a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">'
        "<pic:pic>"
        f'<pic:nvPicPr><pic:cNvPr id="{did}" name="{att(name)}" descr="{att(caption)}"/><pic:cNvPicPr/></pic:nvPicPr>'
        f'<pic:blipFill><a:blip r:embed="{rid}"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
        '<pic:spPr><a:xfrm><a:off x="0" y="0"/>'
        f'<a:ext cx="{cx}" cy="{cy}"/></a:xfrm>'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom>'
        '<a:ln w="6350"><a:solidFill><a:srgbClr val="BFBFBF"/></a:solidFill></a:ln>'
        "</pic:spPr></pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r>"
    )
    img_par = (
        '<w:p><w:pPr><w:keepNext/>'
        '<w:spacing w:before="120" w:after="40" w:line="240" w:lineRule="auto"/>'
        '<w:jc w:val="center"/></w:pPr>' + drawing + "</w:p>"
    )
    cap_par = (
        '<w:p><w:pPr><w:pStyle w:val="Caption"/></w:pPr>'
        + make_run(caption)
        + "</w:p>"
    )
    return img_par + cap_par


# -----------------------------------------------------------------------------
# Analyse des blocs Markdown
# -----------------------------------------------------------------------------
def slugify(text):
    """Reproduit les ancres GitHub (minuscules, accents conservés)."""
    s = text.strip().lower()
    s = re.sub(r"[^\w\s-]", "", s, flags=re.UNICODE)
    s = re.sub(r"\s+", "-", s.strip())
    return s


def is_block_start(line):
    s = line.strip()
    if not s:
        return True
    if s.startswith("```"):
        return True
    if re.match(r"^#{1,6}\s+", s):
        return True
    if re.match(r"^!\[[^\]]*\]\([^)]+\)\s*$", s):
        return True
    if re.match(r"^[-*+]\s+", s):
        return True
    if re.match(r"^\d+\.\s+", s):
        return True
    if re.match(r"^(---+|\*\*\*+)\s*$", s):
        return True
    return False


def split_markdown(text):
    """Découpe le Markdown en blocs : titres, code, images, listes, paragraphes."""
    global CURRENT_CHAPTER, mermaid_rendered, mermaid_code
    mermaid_counter = [0]
    lines = text.splitlines()
    blocks = []
    i = 0
    n = len(lines)

    # 1. Pré-analyse des titres (pour les signets et la table des matières)
    headings = []
    in_code = False
    for line in lines:
        s = line.strip()
        if s.startswith("```"):
            in_code = not in_code
            continue
        if in_code:
            continue
        m = re.match(r"^(#{1,6})\s+(.*?)\s*#*\s*$", line)
        if not m:
            continue
        lvl = len(m.group(1))
        raw = m.group(2).strip()
        if lvl == 1 and raw.lower() == "cloud-webapp":
            continue
        if raw.lower().startswith("table des mati"):
            continue
        bm = f"_Toc_R{len(headings) + 1}"
        headings.append({
            "raw": raw,
            "text": plain_text(raw),
            "level": lvl - 1,          # ## -> niveau 1, ### -> niveau 2
            "bookmark": bm,
            "slug": slugify(raw),
        })

    for h in headings:
        slug_map[h["slug"]] = h["bookmark"]
        if h["level"] <= 2:
            TOC_ENTRIES.append((h["text"], h["level"], h["bookmark"]))

    heading_ptr = 0

    # 2. Conversion des blocs dans l'ordre du fichier
    while i < n:
        raw = lines[i]
        line = raw.rstrip()
        s = line.strip()

        if not s:
            i += 1
            continue

        # --- Bloc de code ou schéma Mermaid ---
        if s.startswith("```"):
            lang = s[3:].strip().lower()
            i += 1
            buf = []
            while i < n and not lines[i].strip().startswith("```"):
                buf.append(lines[i].rstrip())
                i += 1
            i += 1  # saute la ligne de fermeture ```
            content = "\n".join(buf)
            if lang.startswith("mermaid"):
                # Schéma Mermaid : image PNG si le rendu a réussi, sinon code.
                mermaid_counter[0] += 1
                png = os.path.join(TRAVAIL, f"mermaid_{mermaid_counter[0]:03d}.png")
                if os.path.isfile(png):
                    legende = (f"Schéma : {CURRENT_CHAPTER}"
                               if CURRENT_CHAPTER else f"Schéma {mermaid_counter[0]}")
                    blocks.append(image_block(legende, png))
                    mermaid_rendered += 1
                else:
                    blocks.append(label_para("Schéma Mermaid — code source (non rendu)"))
                    blocks.append(code_para(content))
                    mermaid_code += 1
            else:
                blocks.append(code_para(content))
            continue

        # --- Titre ---
        m = re.match(r"^(#{1,6})\s+(.*?)\s*#*\s*$", line)
        if m:
            lvl = len(m.group(1))
            txt = m.group(2).strip()
            if lvl == 1 and txt.lower() == "cloud-webapp":
                i += 1
                continue
            if txt.lower().startswith("table des mati"):
                blocks.append(toc_para(txt))
                blocks.append(toc_field_xml(TOC_ENTRIES))
                # Saut de page : le corps du rapport commence sur une nouvelle page.
                blocks.append('<w:p><w:r><w:br w:type="page"/></w:r></w:p>')
                i += 1
                # Saute l'ancienne liste manuelle de la table des matières
                while i < n and not re.match(r"^#{1,6}\s+", lines[i]):
                    i += 1
                continue
            h = headings[heading_ptr] if heading_ptr < len(headings) else None
            heading_ptr += 1
            level = min(lvl - 1, 3)
            blocks.append(heading_para(level, txt, h["bookmark"] if h else None))
            if level == 1:
                CURRENT_CHAPTER = plain_text(txt)
            i += 1
            continue

        # --- Ligne horizontale ---
        if re.match(r"^(---+|\*\*\*+)\s*$", s):
            blocks.append(paragraph(
                "",
                '<w:spacing w:before="100" w:after="100" w:line="240" w:lineRule="auto"/>'
                '<w:pBdr><w:bottom w:val="single" w:sz="6" w:space="1" w:color="D9D9D9"/></w:pBdr>'
            ))
            i += 1
            continue

        # --- Image seule sur sa ligne ---
        m = re.match(r"^!\[([^\]]*)\]\((.+)\)\s*$", s)
        if m:
            blocks.append(image_block(m.group(1), m.group(2)))
            i += 1
            continue

        # --- Liste à puces ---
        mb = re.match(r"^\s*[-*+]\s+(.*)$", line)
        if mb:
            while i < n:
                mi = re.match(r"^\s*[-*+]\s+(.*)$", lines[i])
                if not mi:
                    break
                blocks.append(
                    '<w:p><w:pPr><w:pStyle w:val="ListParagraph"/>'
                    '<w:numPr><w:ilvl w:val="0"/><w:numId w:val="1"/></w:numPr></w:pPr>'
                    + inline_xml(mi.group(1).strip())
                    + "</w:p>"
                )
                i += 1
            continue

        # --- Liste numérotée (nouvelle numérotation à chaque liste) ---
        mo = re.match(r"^\s*\d+\.\s+(.*)$", line)
        if mo:
            num_id = len(ordered_list_ids) + 2
            ordered_list_ids.append(num_id)
            while i < n:
                mi = re.match(r"^\s*\d+\.\s+(.*)$", lines[i])
                if not mi:
                    break
                blocks.append(
                    '<w:p><w:pPr><w:pStyle w:val="ListParagraph"/>'
                    f'<w:numPr><w:ilvl w:val="0"/><w:numId w:val="{num_id}"/></w:numPr></w:pPr>'
                    + inline_xml(mi.group(1).strip())
                    + "</w:p>"
                )
                i += 1
            continue

        # --- Paragraphe (lignes consécutives, sauts forcés avec deux espaces) ---
        group = []
        while i < n:
            cur = lines[i]
            if not cur.strip() or is_block_start(cur):
                break
            group.append(cur)
            i += 1
        runs = []
        for j, gl in enumerate(group):
            hard = gl.endswith("  ") or gl.rstrip().endswith("\\")
            txt = gl.strip()
            if txt.endswith("\\") and hard:
                txt = txt[:-1].rstrip()
            runs.append(inline_xml(txt))
            if j < len(group) - 1:
                if hard:
                    runs.append("<w:r><w:br/></w:r>")
                else:
                    runs.append('<w:r><w:t xml:space="preserve"> </w:t></w:r>')
        # Si le paragraphe annonce une image ou un schéma, il reste sur la
        # même page que ce qui suit (évite un titre orphelin en bas de page).
        k = i
        while k < n and not lines[k].strip():
            k += 1
        ppr = ""
        if k < n:
            nxt = lines[k].strip()
            if re.match(r"^!\[[^\]]*\]\([^)]+\)\s*$", nxt) or nxt.startswith("```mermaid"):
                ppr = "<w:keepNext/>"
        blocks.append(paragraph("".join(runs), ppr))
    return blocks


ordered_list_ids = []


# -----------------------------------------------------------------------------
# Partie XML : styles, numérotation, en-têtes, pieds de page, réglages
# -----------------------------------------------------------------------------
STYLES_XML = f'''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
<w:docDefaults>
  <w:rPrDefault><w:rPr>
    <w:rFonts w:ascii="{FONT}" w:hAnsi="{FONT}" w:cs="{FONT}" w:eastAsia="{FONT}"/>
    <w:color w:val="{TEXT}"/>
    <w:sz w:val="21"/><w:szCs w:val="21"/>
    <w:lang w:val="fr-CH" w:eastAsia="fr-CH" w:bidi="ar-SA"/>
  </w:rPr></w:rPrDefault>
  <w:pPrDefault><w:pPr>
    <w:spacing w:after="140" w:line="276" w:lineRule="auto"/>
  </w:pPr></w:pPrDefault>
</w:docDefaults>
<w:style w:type="paragraph" w:default="1" w:styleId="Normal">
  <w:name w:val="Normal"/><w:qFormat/>
  <w:pPr><w:widowControl/></w:pPr>
</w:style>
<w:style w:type="paragraph" w:styleId="Heading1">
  <w:name w:val="heading 1"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/>
  <w:uiPriority w:val="9"/><w:qFormat/>
  <w:pPr>
    <w:keepNext/><w:keepLines/>
    <w:pBdr><w:bottom w:val="single" w:sz="12" w:space="6" w:color="{ACCENT}"/></w:pBdr>
    <w:spacing w:before="360" w:after="200" w:line="240" w:lineRule="auto"/>
    <w:outlineLvl w:val="0"/>
  </w:pPr>
  <w:rPr>
    <w:rFonts w:ascii="{FONT}" w:hAnsi="{FONT}"/>
    <w:b/><w:bCs/><w:color w:val="{NAVY}"/>
    <w:sz w:val="36"/><w:szCs w:val="36"/>
  </w:rPr>
</w:style>
<w:style w:type="paragraph" w:styleId="Heading2">
  <w:name w:val="heading 2"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/>
  <w:uiPriority w:val="9"/><w:qFormat/>
  <w:pPr>
    <w:keepNext/><w:keepLines/>
    <w:spacing w:before="280" w:after="120" w:line="240" w:lineRule="auto"/>
    <w:outlineLvl w:val="1"/>
  </w:pPr>
  <w:rPr>
    <w:rFonts w:ascii="{FONT}" w:hAnsi="{FONT}"/>
    <w:b/><w:bCs/><w:color w:val="{NAVY}"/>
    <w:sz w:val="28"/><w:szCs w:val="28"/>
  </w:rPr>
</w:style>
<w:style w:type="paragraph" w:styleId="Heading3">
  <w:name w:val="heading 3"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/>
  <w:uiPriority w:val="9"/><w:qFormat/>
  <w:pPr>
    <w:keepNext/><w:keepLines/>
    <w:spacing w:before="220" w:after="80" w:line="240" w:lineRule="auto"/>
    <w:outlineLvl w:val="2"/>
  </w:pPr>
  <w:rPr>
    <w:rFonts w:ascii="{FONT}" w:hAnsi="{FONT}"/>
    <w:b/><w:bCs/><w:color w:val="{ACCENT}"/>
    <w:sz w:val="23"/><w:szCs w:val="23"/>
  </w:rPr>
</w:style>
<w:style w:type="paragraph" w:styleId="TOCHeading">
  <w:name w:val="TOC Heading"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/>
  <w:uiPriority w:val="39"/><w:qFormat/>
  <w:pPr>
    <w:keepNext/><w:keepLines/><w:pageBreakBefore/>
    <w:pBdr><w:bottom w:val="single" w:sz="12" w:space="6" w:color="{ACCENT}"/></w:pBdr>
    <w:spacing w:before="0" w:after="240" w:line="240" w:lineRule="auto"/>
    <w:outlineLvl w:val="9"/>
  </w:pPr>
  <w:rPr>
    <w:rFonts w:ascii="{FONT}" w:hAnsi="{FONT}"/>
    <w:b/><w:bCs/><w:color w:val="{NAVY}"/>
    <w:sz w:val="36"/><w:szCs w:val="36"/>
  </w:rPr>
</w:style>
<w:style w:type="paragraph" w:styleId="TOC1">
  <w:name w:val="toc 1"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/>
  <w:uiPriority w:val="39"/>
  <w:pPr>
    <w:tabs><w:tab w:val="right" w:leader="dot" w:pos="9026"/></w:tabs>
    <w:spacing w:before="80" w:after="80" w:line="240" w:lineRule="auto"/>
  </w:pPr>
  <w:rPr><w:b/><w:bCs/><w:color w:val="{NAVY}"/><w:sz w:val="22"/><w:szCs w:val="22"/></w:rPr>
</w:style>
<w:style w:type="paragraph" w:styleId="TOC2">
  <w:name w:val="toc 2"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/>
  <w:uiPriority w:val="39"/>
  <w:pPr>
    <w:tabs><w:tab w:val="right" w:leader="dot" w:pos="9026"/></w:tabs>
    <w:spacing w:before="0" w:after="50" w:line="240" w:lineRule="auto"/>
    <w:ind w:left="360"/>
  </w:pPr>
  <w:rPr><w:color w:val="404040"/><w:sz w:val="20"/><w:szCs w:val="20"/></w:rPr>
</w:style>
<w:style w:type="paragraph" w:styleId="ListParagraph">
  <w:name w:val="List Paragraph"/><w:basedOn w:val="Normal"/><w:uiPriority w:val="34"/><w:qFormat/>
  <w:pPr><w:spacing w:after="60"/></w:pPr>
</w:style>
<w:style w:type="paragraph" w:styleId="Code">
  <w:name w:val="Code"/><w:basedOn w:val="Normal"/>
  <w:pPr>
    <w:pBdr>
      <w:top w:val="single" w:sz="4" w:space="6" w:color="{CODE_BORDER}"/>
      <w:left w:val="single" w:sz="4" w:space="6" w:color="{CODE_BORDER}"/>
      <w:bottom w:val="single" w:sz="4" w:space="6" w:color="{CODE_BORDER}"/>
      <w:right w:val="single" w:sz="4" w:space="6" w:color="{CODE_BORDER}"/>
    </w:pBdr>
    <w:shd w:val="clear" w:color="auto" w:fill="{CODE_BG}"/>
    <w:spacing w:before="120" w:after="180" w:line="240" w:lineRule="auto"/>
    <w:ind w:left="170" w:right="170"/>
  </w:pPr>
  <w:rPr>
    <w:rFonts w:ascii="{MONO}" w:hAnsi="{MONO}" w:cs="{MONO}"/>
    <w:sz w:val="16"/><w:szCs w:val="16"/><w:color w:val="1F2328"/>
  </w:rPr>
</w:style>
<w:style w:type="paragraph" w:styleId="Label">
  <w:name w:val="Label"/><w:basedOn w:val="Normal"/>
  <w:pPr><w:keepNext/><w:spacing w:before="140" w:after="40"/></w:pPr>
  <w:rPr>
    <w:b/><w:bCs/><w:color w:val="{ACCENT}"/><w:spacing w:val="20"/>
    <w:sz w:val="17"/><w:szCs w:val="17"/>
  </w:rPr>
</w:style>
<w:style w:type="paragraph" w:styleId="Caption">
  <w:name w:val="caption"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/>
  <w:uiPriority w:val="35"/><w:qFormat/>
  <w:pPr><w:spacing w:before="20" w:after="240"/><w:jc w:val="center"/></w:pPr>
  <w:rPr><w:i/><w:iCs/><w:color w:val="{MUTED}"/><w:sz w:val="18"/><w:szCs w:val="18"/></w:rPr>
</w:style>
<w:style w:type="character" w:styleId="Hyperlink">
  <w:name w:val="Hyperlink"/>
  <w:rPr><w:color w:val="0563C1"/><w:u w:val="single"/></w:rPr>
</w:style>
</w:styles>'''


def numbering_xml(num_ids):
    nums = ['<w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>']
    for nid in num_ids:
        nums.append(
            f'<w:num w:numId="{nid}"><w:abstractNumId w:val="1"/>'
            '<w:lvlOverride w:ilvl="0"><w:startOverride w:val="1"/></w:lvlOverride></w:num>'
        )
    return f'''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:numbering xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
<w:abstractNum w:abstractNumId="0">
  <w:multiLevelType w:val="singleLevel"/>
  <w:lvl w:ilvl="0">
    <w:start w:val="1"/><w:numFmt w:val="bullet"/>
    <w:lvlText w:val="•"/><w:lvlJc w:val="left"/>
    <w:pPr><w:ind w:left="720" w:hanging="360"/></w:pPr>
    <w:rPr><w:rFonts w:ascii="{FONT}" w:hAnsi="{FONT}" w:hint="default"/></w:rPr>
  </w:lvl>
</w:abstractNum>
<w:abstractNum w:abstractNumId="1">
  <w:multiLevelType w:val="singleLevel"/>
  <w:lvl w:ilvl="0">
    <w:start w:val="1"/><w:numFmt w:val="decimal"/>
    <w:suff w:val="tab"/>
    <w:lvlText w:val="%1."/><w:lvlJc w:val="left"/>
    <w:pPr><w:ind w:left="720" w:hanging="360"/></w:pPr>
  </w:lvl>
</w:abstractNum>
{"".join(nums)}
</w:numbering>'''


def field_run(instr, cached="1", rpr=""):
    return (
        f'<w:r>{rpr}<w:fldChar w:fldCharType="begin"/></w:r>'
        f'<w:r>{rpr}<w:instrText xml:space="preserve"> {instr} </w:instrText></w:r>'
        f'<w:r>{rpr}<w:fldChar w:fldCharType="separate"/></w:r>'
        f'<w:r>{rpr}<w:t>{cached}</w:t></w:r>'
        f'<w:r>{rpr}<w:fldChar w:fldCharType="end"/></w:r>'
    )


def header_xml():
    small = rpr_xml(size=16, color=MUTED)
    runs = (
        f'<w:r>{small}<w:t xml:space="preserve">Cloud-Webapp — Rapport de projet</w:t></w:r>'
        "<w:r><w:tab/></w:r>"
        f'<w:r>{small}<w:t xml:space="preserve">Je donne, je prête — ETML</w:t></w:r>'
    )
    return (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<w:hdr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        "<w:p><w:pPr>"
        '<w:pBdr><w:bottom w:val="single" w:sz="4" w:space="4" w:color="D0D7DE"/></w:pBdr>'
        '<w:tabs><w:tab w:val="right" w:pos="9026"/></w:tabs>'
        '<w:spacing w:before="0" w:after="0" w:line="240" w:lineRule="auto"/>'
        "</w:pPr>" + runs + "</w:p></w:hdr>"
    )


def empty_header_xml():
    return (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<w:hdr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
        '<w:p><w:pPr><w:spacing w:after="0" w:line="240" w:lineRule="auto"/></w:pPr></w:p>'
        "</w:hdr>"
    )


def footer_xml():
    small = rpr_xml(size=16, color=MUTED)
    runs = (
        f'<w:r>{small}<w:t xml:space="preserve">ETML · Cloud-Webapp — Rapport de projet</w:t></w:r>'
        "<w:r><w:tab/></w:r>"
        f'<w:r>{small}<w:t xml:space="preserve">Page </w:t></w:r>'
        + field_run("PAGE", "1", small)
        + f'<w:r>{small}<w:t xml:space="preserve"> sur </w:t></w:r>'
        + field_run("NUMPAGES", "1", small)
    )
    return (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<w:ftr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        "<w:p><w:pPr>"
        '<w:pBdr><w:top w:val="single" w:sz="4" w:space="4" w:color="D0D7DE"/></w:pBdr>'
        '<w:tabs><w:tab w:val="right" w:pos="9026"/></w:tabs>'
        '<w:spacing w:before="0" w:after="0" w:line="240" w:lineRule="auto"/>'
        "</w:pPr>" + runs + "</w:p></w:ftr>"
    )


def empty_footer_xml():
    return (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<w:ftr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
        '<w:p><w:pPr><w:spacing w:after="0" w:line="240" w:lineRule="auto"/></w:pPr></w:p>'
        "</w:ftr>"
    )


SETTINGS_XML = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:settings xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:zoom w:percent="100"/>
  <w:defaultTabStop w:val="720"/>
  <w:updateFields w:val="true"/>
  <w:compat>
    <w:compatSetting w:name="compatibilityMode" w:uri="http://schemas.microsoft.com/office/word" w:val="15"/>
  </w:compat>
</w:settings>'''


# -----------------------------------------------------------------------------
# Assemblage du document
# -----------------------------------------------------------------------------
def main():
    with open(SOURCE, "r", encoding="utf-8") as fh:
        text = fh.read()

    body_blocks = split_markdown(text)

    # Page de garde + table des matières + corps du rapport
    cover = build_cover()
    body_xml = cover + "".join(body_blocks)

    # Section : format A4, marges 2,54 cm, en-tête/pied, page de garde sans en-tête
    sect_pr = (
        "<w:sectPr>"
        '<w:headerReference w:type="default" r:id="rId4"/>'
        '<w:headerReference w:type="first" r:id="rId5"/>'
        '<w:footerReference w:type="default" r:id="rId6"/>'
        '<w:footerReference w:type="first" r:id="rId7"/>'
        '<w:pgSz w:w="11906" w:h="16838"/>'
        '<w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440" '
        'w:header="708" w:footer="708" w:gutter="0"/>'
        '<w:cols w:space="720"/>'
        "<w:titlePg/>"
        '<w:docGrid w:linePitch="360"/>'
        "</w:sectPr>"
    )

    document_xml = (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<w:document '
        'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
        'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
        'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
        'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture">'
        "<w:body>" + body_xml + sect_pr + "</w:body></w:document>"
    )

    # Relations du document (styles, réglages, numérotation, en-têtes, images, liens)
    rels = [
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>',
        '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/settings" Target="settings.xml"/>',
        '<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering" Target="numbering.xml"/>',
        '<Relationship Id="rId4" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/header" Target="header1.xml"/>',
        '<Relationship Id="rId5" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/header" Target="header2.xml"/>',
        '<Relationship Id="rId6" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/footer" Target="footer1.xml"/>',
        '<Relationship Id="rId7" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/footer" Target="footer2.xml"/>',
    ]
    for url, rid in external_links.items():
        rels.append(
            f'<Relationship Id="{rid}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/hyperlink" '
            f'Target="{att(url)}" TargetMode="External"/>'
        )
    for rid, name, _data in images:
        rels.append(
            f'<Relationship Id="{rid}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" '
            f'Target="media/{name}"/>'
        )
    document_rels_xml = (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        + "".join(rels)
        + "</Relationships>"
    )

    content_types = (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Default Extension="png" ContentType="image/png"/>'
        '<Default Extension="jpeg" ContentType="image/jpeg"/>'
        '<Default Extension="gif" ContentType="image/gif"/>'
        '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
        '<Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
        '<Override PartName="/word/settings.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.settings+xml"/>'
        '<Override PartName="/word/numbering.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml"/>'
        '<Override PartName="/word/header1.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.header+xml"/>'
        '<Override PartName="/word/header2.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.header+xml"/>'
        '<Override PartName="/word/footer1.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.footer+xml"/>'
        '<Override PartName="/word/footer2.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.footer+xml"/>'
        '<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>'
        '<Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>'
        "</Types>"
    )

    root_rels = (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
        '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>'
        '<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/>'
        "</Relationships>"
    )

    now = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    core_xml = (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<cp:coreProperties '
        'xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" '
        'xmlns:dc="http://purl.org/dc/elements/1.1/" '
        'xmlns:dcterms="http://purl.org/dc/terms/" '
        'xmlns:dcmitype="http://purl.org/dc/dcmitype/" '
        'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">'
        "<dc:title>Cloud-Webapp — Rapport de projet</dc:title>"
        "<dc:creator>Gianmarco Ruberti et Damien Rochat</dc:creator>"
        "<cp:lastModifiedBy>ETML</cp:lastModifiedBy>"
        "<dc:subject>Migration de l'application Je donne, je prête vers Azure PaaS</dc:subject>"
        "<cp:keywords>Azure, PaaS, AdonisJS, MSAL, GitHub Actions, ETML</cp:keywords>"
        f'<dcterms:created xsi:type="dcterms:W3CDTF">{now}</dcterms:created>'
        f'<dcterms:modified xsi:type="dcterms:W3CDTF">{now}</dcterms:modified>'
        "</cp:coreProperties>"
    )

    app_xml = (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties">'
        "<Application>Microsoft Office Word</Application>"
        "<Company>ETML</Company>"
        "</Properties>"
    )

    # Contenu de l'archive .docx
    files = [
        ("[Content_Types].xml", content_types),
        ("_rels/.rels", root_rels),
        ("docProps/core.xml", core_xml),
        ("docProps/app.xml", app_xml),
        ("word/document.xml", document_xml),
        ("word/styles.xml", STYLES_XML),
        ("word/settings.xml", SETTINGS_XML),
        ("word/numbering.xml", numbering_xml(ordered_list_ids)),
        ("word/header1.xml", header_xml()),
        ("word/header2.xml", empty_header_xml()),
        ("word/footer1.xml", footer_xml()),
        ("word/footer2.xml", empty_footer_xml()),
        ("word/_rels/document.xml.rels", document_rels_xml),
    ]
    for _rid, name, data in images:
        files.append((f"word/media/{name}", data))

    # Écriture de l'archive ZIP au format .docx
    with zipfile.ZipFile(SORTIE, "w", zipfile.ZIP_DEFLATED) as zf:
        for name, data in files:
            if isinstance(data, str):
                data = data.encode("utf-8")
            zf.writestr(name, data)

    print(f"  Sections      : {len(TOC_ENTRIES)} entrées dans la table des matières")
    print(f"  Images        : {len(images)} intégrée(s)")
    print(f"  Schémas Mermaid : {mermaid_rendered} en image, {mermaid_code} en code source")
    print(f"  Liens externes: {len(external_links)}")
    print(f"  Fichier créé  : {SORTIE} ({os.path.getsize(SORTIE)} octets)")


if __name__ == "__main__":
    main()
PYCODE

# -----------------------------------------------------------------------------
# 6. Message final
# -----------------------------------------------------------------------------
echo "Terminé. Ouvrez le rapport dans Word : Doc/Rapport_Cloud-Webapp.docx"
