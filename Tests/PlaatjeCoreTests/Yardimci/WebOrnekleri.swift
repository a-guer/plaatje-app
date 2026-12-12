import Foundation

/// HTML örnekleri (dize sabitleri; test hedefine dosya kaynağı eklenmez).
enum WebOrnekleri {
    static let haberParagraflari = [
        "Kinderen in Nederland fietsen weer vaker naar school dan vijf jaar geleden. Dat blijkt uit nieuw onderzoek van het Centraal Bureau voor de Statistiek, dat vandaag is gepubliceerd. Vooral in de grote steden is de stijging duidelijk te zien.",
        "Volgens de onderzoekers komt dat onder meer door de nieuwe fietspaden die gemeenten de afgelopen jaren hebben aangelegd. Ouders vinden de route naar school daardoor veiliger en laten hun kinderen vaker alleen gaan.",
        "In Utrecht fietst nu bijna zeventig procent van de basisschoolkinderen naar school. In Rotterdam en Amsterdam ligt dat percentage iets lager, maar ook daar groeit het aantal fietsende kinderen elk jaar een beetje.",
        "Scholen zijn blij met de ontwikkeling. Een directeur uit Zwolle vertelt dat kinderen die fietsen frisser in de klas zitten en beter opletten. Bovendien staan er 's ochtends minder auto's voor de deur van de school.",
        "Toch maken sommige ouders zich nog zorgen over drukke kruispunten. Het ministerie wil daarom volgend jaar extra geld uittrekken voor veilige oversteekplaatsen bij scholen, zodat nog meer kinderen zelfstandig kunnen fietsen.",
    ]

    /// Haber sayfası: menü, çerez kutusu, `<article>` (başlık + 5 paragraf), "Lees ook", altbilgi.
    static let haber = """
    <!DOCTYPE html>
    <html lang="nl">
    <head>
      <meta charset="utf-8">
      <title>Kinderen fietsen vaker naar school | NOS</title>
      <style>body { font-family: sans-serif; } p::before { content: "<p>stijl</p>"; }</style>
      <script>var menu = "<p>Dit is geen tekst uit het artikel maar uit een script</p>";</script>
    </head>
    <body>
      <nav class="hoofdmenu"><ul><li><a href="/">Nieuws</a></li><li><a href="/sport">Sport</a></li>
        <li><a href="/weer">Weerbericht vandaag</a></li><li><a href="/uitzendingen">Alle uitzendingen bekijken</a></li></ul></nav>
      <div class="cookie-consent" role="dialog">
        <p>Wij gebruiken cookies om onze website te verbeteren en om advertenties te tonen.</p>
        <button>Accepteer cookies</button>
      </div>
      <header class="site-kop"><a href="/">NOS Nieuws</a> <span>Binnenland en buitenland</span></header>
      <main>
        <article>
          <h1>Kinderen fietsen vaker naar school</h1>
          <p>\(haberParagraflari[0])</p>
          <p>\(haberParagraflari[1])
          <p>\(haberParagraflari[2].replacingOccurrences(of: "zeventig procent", with: "zeventig&nbsp;procent"))</p>
          <!-- <p>Commentaar dat nooit getoond wordt, met meerdere woorden erin.</p> -->
          <p>\(haberParagraflari[3].replacingOccurrences(of: "'s ochtends", with: "&#x27;s ochtends"))</p>
          <p>\(haberParagraflari[4])</p>
          <div class="share-knoppen"><a href="#">Deel dit artikel op sociale media</a></div>
        </article>
        <aside class="related">
          <h2>Lees ook</h2>
          <ul><li><a href="/a">Meer fietsers op de weg dan ooit tevoren</a></li>
          <li><a href="/b">Gemeente bouwt nieuwe fietsenstalling bij station</a></li></ul>
        </aside>
      </main>
      <footer><p>Copyright NOS, alle rechten voorbehouden. Over de NOS en contact.</p></footer>
    </body>
    </html>
    """

    static let blogTekst = [
        "Gisteren ben ik met de trein naar Haarlem gegaan om de oude stad te bekijken. Het was mooi weer en er liepen veel mensen over de markt.",
        "In de Grote Kerk hoorde ik iemand op het orgel spelen. Ik ben een half uur blijven zitten en heb alleen maar geluisterd naar de muziek.",
        "Daarna heb ik bij een klein café aan het water koffie gedronken met appeltaart. De eigenaar vertelde me alles over de geschiedenis van de buurt.",
        "Aan het eind van de middag ben ik langs de molen teruggelopen naar het station. Volgende maand wil ik graag nog een keer gaan.",
    ]

    /// Ne `<article>` ne `<main>`: bağlantı dolu kenar çubuğu ve metin kabı.
    static let blog = """
    <html><head><title>Een dag in Haarlem</title></head><body>
    <div class="zijbalk">
      <p><a href="/1">Mijn reis naar Gent</a> <a href="/2">Fietsen langs de Vecht</a> <a href="/3">Een weekend Texel</a></p>
      <ul><li><a href="/4">Archief van vorig jaar</a></li><li><a href="/5">Alle berichten over treinen</a></li>
      <li><a href="/6">Over deze blog en mij</a></li></ul>
    </div>
    <div class="tekst">
      <h2>Een dag in Haarlem</h2>
      <p>\(blogTekst[0])</p><p>\(blogTekst[1])</p><p>\(blogTekst[2])</p><p>\(blogTekst[3])</p>
    </div>
    </body></html>
    """

    static let guvensizBloklar = [
        "Utrecht wil dat meer mensen met de fiets naar het centrum komen. Daarom komen er dit jaar drie nieuwe fietsenstallingen bij het station en de markt.",
        "Home Over ons Contact Nieuws Agenda",
        "De stallingen zijn de eerste vierentwintig uur gratis. Daarna betaal je een kleine bijdrage per dag, die je met je pinpas kunt voldoen.",
    ]

    /// Güveni düşük sayfa: kısa, tek kapta üç blok (ortadaki yalnız bağlantı).
    static let guvensiz = """
    <html><head><title>Nieuwe stallingen in de stad - Gemeente Utrecht</title></head><body>
    <div>
      <p>\(guvensizBloklar[0])</p>
      <p><a href="/">Home</a> <a href="/over">Over ons</a> <a href="/c">Contact</a> <a href="/n">Nieuws</a> <a href="/a">Agenda</a></p>
      <p>\(guvensizBloklar[2])</p>
    </div>
    </body></html>
    """

    /// Yalnız çerez duvarında metin olan sayfa.
    static let cerezDuvari = """
    <html><head><title>Even geduld</title></head><body>
    <div class="cookie-consent"><h2>Jouw privacy</h2>
    <p>Wij en onze partners gebruiken cookies en vergelijkbare technieken om je ervaring te verbeteren, om advertenties
    te personaliseren en om het gebruik van onze website te meten. Door op accepteren te klikken ga je hiermee akkoord.
    Je kunt je keuze op elk moment aanpassen via de instellingen onderaan iedere pagina van deze website.</p>
    <button>Accepteren</button></div>
    </body></html>
    """

    /// JavaScript'le dolan sayfa: gövdede metin yok.
    static let jsSayfasi = """
    <!doctype html><html><head><title>App</title></head><body><div id="root"></div>
    <script>document.getElementById('root').innerHTML = '<p>' + 'heel veel tekst die pas later komt '.repeat(50) + '</p>';</script>
    </body></html>
    """

    // MARK: Gerçek yapılardan kırpılmış örnekler (metin uydurma, yapı gerçek)

    static let nosParagraflari = [
        "In een fabriek in Delfzijl is vanochtend een grote brand uitgebroken. De brandweer was met veel wagens aanwezig en had het vuur na een paar uur onder controle.",
        "Omwonenden kregen het advies om ramen en deuren dicht te houden vanwege de rook. Er raakte niemand gewond, laat de veiligheidsregio weten.",
        "Hoe de brand kon ontstaan, wordt nog onderzocht. Volgens het bedrijf ging het mis bij een leiding in een van de hallen.",
    ]

    /// NOS: CSS-modül sınıf adları; ara başlık `…_headerElement`, karusel gezintisi `…_navigation`,
    /// paylaşım listesi `…_shareList` (makalenin içinde).
    static let nosBenzeri = """
    <html><head><title>Brand bij fabriek in Delfzijl | NOS</title>
    <meta property="og:title" content="Brand bij fabriek in Delfzijl"></head><body>
    <div class="Hq3Za_header"><nav class="dDzwOq_navigation"><a href="/">Nieuws</a> <a href="/sport">Sport</a></nav></div>
    <main id="content"><article class="YPJt8q_article">
      <h1 class="YPJt8q_title">Brand bij fabriek in Delfzijl</h1>
      <div class="YPJt8q_text">
        <p>\(nosParagraflari[0])</p><p>\(nosParagraflari[1])</p>
        <h2 class="YPJt8q_headerElement">Wat is er gebeurd?</h2>
        <div class="kV3pQa_carousel"><div class="dDzwOq_navigation"><span>Vorige</span> <span>Slide 1 van 10</span>
          <span>Volgende</span></div></div>
        <p>\(nosParagraflari[2])</p>
      </div>
      <div class="n9CV8a_shareList"><div class="J8bhpq_shareList">
        <a href="#">X (opent in nieuw venster)</a> <a href="#">E-mail (opent in nieuw venster)</a>
        <a href="#">Facebook (opent in nieuw venster)</a> <a href="#">WhatsApp (opent in nieuw venster)</a>
      </div></div>
    </article></main>
    <footer><p>NOS, alle rechten voorbehouden en meer.</p></footer>
    </body></html>
    """

    static var nosMetni: String {
        [nosParagraflari[0], nosParagraflari[1], "Wat is er gebeurd?", nosParagraflari[2]].joined(separator: "\n\n")
    }

    static let wikiParagraflari = [
        "Een fiets is een voertuig met twee wielen dat wordt voortbewogen door de spierkracht van de berijder via pedalen.",
        "In Nederland zijn er meer fietsen dan inwoners, en de fiets wordt veel gebruikt voor korte ritten naar werk en school.",
        "De eerste loopfiets werd in het begin van de negentiende eeuw gebouwd en had nog geen pedalen of ketting.",
    ]

    /// nl.wikipedia (Vector 2022): içerik `<main>` içinde; altta `div.printfooter` ("Overgenomen van …").
    static let wikipediaBenzeri = """
    <html><head><title>Fiets - Wikipedia</title></head><body class="skin-vector skin--responsive">
    <div class="mw-page-container"><div class="vector-header-container"><div class="vector-header">
      <span>Hoofdmenu</span> <a href="/">Hoofdpagina</a></div></div>
    <div class="mw-content-container"><main id="content" class="mw-body">
      <h1 id="firstHeading" class="firstHeading mw-first-heading"><span class="mw-page-title-main">Fiets</span></h1>
      <div id="bodyContent" class="vector-body">
        <div id="mw-content-text" class="mw-body-content"><div class="mw-content-ltr mw-parser-output">
          <p>\(wikiParagraflari[0])</p><p>\(wikiParagraflari[1])</p>
          <h2 id="Geschiedenis">Geschiedenis</h2><p>\(wikiParagraflari[2])</p>
        </div></div>
        <div class="printfooter" data-nosnippet="">Overgenomen van "<a dir="ltr"
          href="https://nl.wikipedia.org/w/index.php?title=Fiets&amp;oldid=123">https://nl.wikipedia.org/w/index.php?title=Fiets&amp;oldid=123</a>"</div>
      </div>
    </main></div>
    <div class="vector-settings" id="p-dock-bottom"><ul><li><a href="#">Mobiele weergave</a></li></ul></div>
    </div></body></html>
    """
}
