<!--#include file="includes/inc-common.asp"-->
<%
'--------------------------------------------------------------------------
' cont_Area riservata_App FortLink.asp (29/11/2026) - configurazione app FortLink
' Indirizzo: Default.asp?np=Area riservata&nsp=App FortLink
' Per tutti gli utenti del portale (anche i clienti): QR code e stringa per
' configurare l'app RustDesk ufficiale (iPhone/iPad) sul server FortLink.
' Il QR contiene "config=" + la stessa stringa della pagina di download.
' Prefisso Fla_.
'--------------------------------------------------------------------------
Call Fla_Pagina()

Sub Fla_Pagina()
	Login_Check( UT_NORMALE )
	Call ContTitle( "app FortLink su iPhone e iPad" )
	Call MenuLogin( Array( _
		"Pagina di download FortLink", "images/menuLista.gif", "https://fortlink.infoservicelab.it/", "" ))
	%>
	<style>
		.fla { max-width:760px; font-family:Arial, Helvetica, sans-serif; color:#1F2A3C; }
		.fla .box { background:#fff; border:1px solid #D5DCE6; border-radius:8px; padding:16px 18px; margin:0 0 14px 0; }
		.fla h3 { margin:0 0 8px 0; color:#1A3564; font-size:15px; }
		.fla .qr { float:right; margin:0 0 10px 16px; text-align:center; font-size:12px; color:#566275; }
		.fla .qr svg { width:250px; height:250px; display:block; }
		.fla ol li { margin-bottom:6px; line-height:1.4; }
		.fla code { background:#F3F6FA; border:1px solid #D5DCE6; padding:1px 5px; border-radius:4px; font-size:12px; word-break:break-all; }
		.fla .bottone { display:inline-block; background:#1A3564; color:#fff; padding:9px 14px; border-radius:6px; border:0; font-weight:bold; cursor:pointer; text-decoration:none; }
		.fla .ok { color:#1E7B34; font-weight:bold; display:none; margin-left:6px; }
		.fla .clear { clear:both; }
	</style>
	<div class="fla">
	<div class="box">
		<div class="qr"><svg xmlns="http://www.w3.org/2000/svg" width="378" height="378" class="segno"><path transform="scale(6)" class="qrline" stroke="#1a3564" d="M3 3.5h7m2 0h1m2 0h3m1 0h1m2 0h2m2 0h3m2 0h3m1 0h1m4 0h6m2 0h3m2 0h7m-57 1h1m5 0h1m3 0h1m3 0h2m1 0h1m1 0h5m11 0h1m4 0h1m3 0h2m1 0h1m2 0h1m5 0h1m-57 1h1m1 0h3m1 0h1m1 0h5m4 0h2m1 0h2m2 0h2m2 0h1m1 0h2m2 0h1m1 0h1m7 0h4m2 0h1m1 0h3m1 0h1m-57 1h1m1 0h3m1 0h1m1 0h2m1 0h1m1 0h5m2 0h1m3 0h1m1 0h1m6 0h6m4 0h1m3 0h1m2 0h1m1 0h3m1 0h1m-57 1h1m1 0h3m1 0h1m1 0h1m5 0h1m4 0h1m1 0h1m1 0h2m1 0h6m3 0h1m1 0h1m2 0h3m2 0h1m1 0h1m2 0h1m1 0h3m1 0h1m-57 1h1m5 0h1m1 0h1m1 0h1m3 0h2m2 0h1m1 0h2m3 0h2m3 0h1m2 0h2m1 0h2m1 0h1m1 0h2m1 0h3m3 0h1m5 0h1m-57 1h7m1 0h1m1 0h1m1 0h1m1 0h1m1 0h1m1 0h1m1 0h1m1 0h1m1 0h1m1 0h1m1 0h1m1 0h1m1 0h1m1 0h1m1 0h1m1 0h1m1 0h1m1 0h1m1 0h1m1 0h1m1 0h1m1 0h7m-49 1h1m4 0h1m2 0h1m1 0h3m3 0h3m3 0h1m1 0h1m1 0h1m7 0h3m1 0h1m1 0h1m-49 1h1m1 0h5m3 0h1m6 0h2m2 0h1m1 0h1m2 0h6m1 0h5m3 0h3m4 0h1m1 0h5m-55 1h1m2 0h3m2 0h1m2 0h1m2 0h2m7 0h3m3 0h2m1 0h1m1 0h1m2 0h1m1 0h4m1 0h1m2 0h3m2 0h1m1 0h3m-57 1h1m2 0h1m1 0h3m1 0h3m1 0h1m3 0h1m2 0h1m1 0h1m1 0h2m1 0h1m2 0h1m2 0h1m3 0h2m2 0h1m2 0h1m4 0h1m1 0h2m1 0h2m-55 1h1m1 0h1m3 0h1m1 0h3m5 0h1m1 0h4m1 0h2m4 0h1m3 0h4m1 0h2m3 0h3m3 0h5m-55 1h1m2 0h1m2 0h1m4 0h2m7 0h1m1 0h1m1 0h4m3 0h1m1 0h2m1 0h2m3 0h3m1 0h2m2 0h1m3 0h3m-53 1h2m6 0h1m3 0h1m2 0h4m1 0h1m1 0h2m2 0h2m4 0h3m2 0h3m4 0h3m6 0h1m-53 1h8m5 0h2m3 0h1m3 0h2m3 0h1m1 0h2m1 0h2m1 0h1m4 0h2m4 0h2m3 0h1m-56 1h1m4 0h1m1 0h1m1 0h2m1 0h1m3 0h2m1 0h2m1 0h2m1 0h2m1 0h2m1 0h4m2 0h1m2 0h1m1 0h2m6 0h1m1 0h5m-56 1h1m1 0h1m1 0h4m2 0h1m2 0h3m3 0h4m5 0h2m4 0h2m1 0h1m2 0h3m3 0h1m1 0h1m6 0h1m-55 1h1m1 0h1m4 0h1m1 0h1m1 0h4m1 0h3m1 0h4m4 0h1m1 0h1m8 0h2m1 0h1m2 0h3m1 0h2m2 0h2m-57 1h1m2 0h1m2 0h1m3 0h1m1 0h1m1 0h1m1 0h3m1 0h2m2 0h2m1 0h1m1 0h1m1 0h1m5 0h5m1 0h2m2 0h1m2 0h6m-52 1h1m3 0h2m1 0h1m1 0h3m2 0h1m1 0h3m1 0h2m3 0h1m2 0h2m2 0h1m4 0h1m2 0h2m1 0h1m1 0h1m1 0h2m1 0h1m-55 1h1m2 0h2m1 0h5m5 0h3m1 0h2m1 0h1m1 0h2m4 0h1m1 0h1m1 0h3m1 0h1m1 0h3m2 0h2m2 0h1m2 0h1m1 0h1m-56 1h1m1 0h2m4 0h1m7 0h1m2 0h2m3 0h3m2 0h1m1 0h2m8 0h2m5 0h1m2 0h2m1 0h1m-52 1h1m1 0h4m1 0h2m6 0h2m5 0h1m2 0h1m1 0h1m2 0h1m3 0h1m1 0h1m2 0h1m2 0h1m1 0h4m2 0h1m1 0h1m-55 1h5m3 0h1m1 0h3m1 0h7m3 0h1m1 0h1m1 0h1m3 0h1m1 0h1m1 0h1m2 0h1m1 0h2m2 0h2m3 0h6m-57 1h1m1 0h2m1 0h3m3 0h1m1 0h1m1 0h4m2 0h1m1 0h2m4 0h4m1 0h3m1 0h1m4 0h1m1 0h3m2 0h1m4 0h1m-56 1h1m1 0h4m1 0h1m1 0h3m4 0h1m1 0h1m2 0h1m1 0h4m3 0h1m1 0h1m2 0h2m4 0h3m1 0h1m2 0h2m1 0h2m2 0h2m-56 1h8m1 0h3m8 0h1m4 0h9m2 0h6m3 0h9m-55 1h2m2 0h1m3 0h1m3 0h1m2 0h2m1 0h1m7 0h1m3 0h1m1 0h2m1 0h3m1 0h1m1 0h2m2 0h1m2 0h1m3 0h1m1 0h1m-54 1h4m1 0h1m1 0h1m2 0h1m1 0h5m1 0h2m1 0h2m2 0h1m1 0h1m1 0h2m3 0h4m2 0h3m4 0h1m1 0h1m1 0h2m1 0h1m-53 1h2m3 0h1m2 0h1m1 0h1m1 0h1m1 0h1m1 0h1m1 0h1m1 0h4m3 0h4m2 0h2m2 0h5m2 0h2m3 0h3m1 0h1m-55 1h8m1 0h1m1 0h4m1 0h1m1 0h3m3 0h5m5 0h1m5 0h5m1 0h5m1 0h2m-56 1h6m1 0h1m1 0h1m1 0h1m1 0h1m1 0h2m1 0h1m1 0h2m2 0h1m1 0h1m2 0h1m1 0h3m2 0h2m3 0h3m1 0h1m5 0h2m1 0h3m-55 1h2m1 0h2m3 0h2m2 0h1m1 0h10m1 0h2m5 0h2m2 0h1m2 0h3m1 0h2m1 0h1m1 0h4m1 0h1m-55 1h1m1 0h1m3 0h2m1 0h1m1 0h2m1 0h3m2 0h1m3 0h1m1 0h1m2 0h1m2 0h1m4 0h1m4 0h2m3 0h2m6 0h2m-57 1h3m1 0h4m2 0h2m2 0h2m1 0h1m2 0h1m1 0h5m1 0h1m1 0h1m2 0h3m3 0h2m1 0h1m2 0h1m2 0h2m3 0h2m1 0h1m-56 1h2m4 0h1m2 0h1m4 0h1m4 0h2m2 0h1m4 0h1m1 0h1m1 0h1m1 0h2m4 0h2m2 0h3m1 0h1m1 0h4m-53 1h1m2 0h2m2 0h1m3 0h1m1 0h1m1 0h4m2 0h1m3 0h1m3 0h1m2 0h3m1 0h1m2 0h3m1 0h2m1 0h3m1 0h1m1 0h1m-53 1h1m1 0h1m2 0h1m1 0h2m2 0h3m1 0h1m3 0h1m1 0h2m1 0h1m1 0h1m3 0h1m3 0h2m2 0h3m4 0h5m4 0h1m-57 1h2m2 0h1m1 0h1m2 0h1m3 0h2m4 0h1m7 0h4m5 0h2m4 0h4m2 0h2m1 0h5m-56 1h3m1 0h1m2 0h1m9 0h2m2 0h2m1 0h1m1 0h1m1 0h8m1 0h3m3 0h2m1 0h1m3 0h7m-56 1h4m1 0h2m1 0h1m4 0h3m1 0h2m1 0h2m1 0h2m1 0h4m2 0h4m1 0h1m1 0h3m2 0h1m3 0h1m5 0h1m-56 1h3m1 0h1m2 0h1m2 0h2m4 0h1m2 0h3m1 0h2m1 0h1m2 0h2m1 0h1m3 0h5m1 0h1m5 0h3m2 0h1m1 0h1m-56 1h1m2 0h1m1 0h3m1 0h1m2 0h4m2 0h1m4 0h4m1 0h5m2 0h1m4 0h2m1 0h1m1 0h3m5 0h1m1 0h1m-53 1h1m1 0h1m1 0h1m1 0h6m2 0h3m4 0h1m4 0h3m2 0h1m1 0h1m4 0h3m1 0h1m1 0h4m1 0h5m-55 1h1m1 0h1m1 0h4m5 0h1m1 0h1m1 0h2m1 0h1m2 0h3m2 0h1m2 0h1m1 0h2m1 0h1m2 0h3m2 0h1m3 0h3m-52 1h2m2 0h1m1 0h1m1 0h2m2 0h7m1 0h1m1 0h2m1 0h1m2 0h3m3 0h3m2 0h4m12 0h1m-57 1h1m1 0h1m2 0h2m1 0h1m1 0h1m2 0h1m3 0h2m2 0h1m4 0h1m3 0h1m2 0h1m1 0h1m1 0h1m3 0h2m1 0h6m1 0h5m-56 1h5m2 0h1m1 0h1m1 0h3m1 0h2m1 0h1m3 0h1m4 0h1m1 0h4m1 0h2m1 0h1m2 0h1m3 0h1m5 0h1m1 0h3m-49 1h2m5 0h7m1 0h1m3 0h6m2 0h4m1 0h1m2 0h3m1 0h2m1 0h5m3 0h1m-49 1h1m1 0h2m2 0h1m2 0h2m2 0h4m1 0h1m3 0h1m1 0h1m1 0h4m3 0h2m1 0h1m3 0h1m3 0h1m1 0h1m-55 1h7m2 0h1m2 0h3m1 0h1m3 0h1m1 0h3m1 0h1m1 0h1m1 0h4m4 0h1m2 0h2m2 0h4m1 0h1m1 0h4m-56 1h1m5 0h1m1 0h2m1 0h2m1 0h2m1 0h5m1 0h1m2 0h1m3 0h2m2 0h3m1 0h2m2 0h2m1 0h2m1 0h1m3 0h3m-55 1h1m1 0h3m1 0h1m1 0h1m4 0h2m1 0h1m1 0h1m1 0h1m1 0h1m1 0h8m1 0h1m2 0h2m4 0h2m1 0h1m1 0h6m1 0h1m1 0h1m-57 1h1m1 0h3m1 0h1m1 0h3m2 0h2m4 0h2m1 0h2m2 0h2m1 0h2m1 0h1m2 0h3m1 0h2m1 0h2m3 0h1m5 0h1m-54 1h1m1 0h3m1 0h1m1 0h1m1 0h1m1 0h2m1 0h1m1 0h6m2 0h2m2 0h3m1 0h1m2 0h1m1 0h1m3 0h1m1 0h5m1 0h1m2 0h1m-54 1h1m5 0h1m2 0h1m2 0h5m1 0h1m1 0h1m1 0h2m1 0h1m1 0h1m1 0h3m1 0h1m1 0h1m2 0h1m5 0h1m1 0h1m2 0h1m3 0h2m-55 1h7m1 0h1m3 0h1m3 0h1m1 0h1m3 0h1m2 0h1m1 0h1m1 0h3m1 0h1m1 0h3m3 0h3m1 0h2m2 0h1m2 0h1m2 0h1"/></svg>Inquadra con l'app</div>
		<h3>Configura l'app in un minuto</h3>
		<p>Su iPhone e iPad si usa l'app ufficiale <strong>RustDesk Remote Desktop</strong>: serve per <strong>controllare</strong> i computer (Apple non permette che un iPhone venga controllato a distanza).</p>
		<ol>
			<li>Installa l'app dall'<a href="https://apps.apple.com/app/id1581225015" target="_blank" rel="noopener">App Store</a>.</li>
			<li>Nell'app apri <strong>Impostazioni &rarr; Server ID/Relay</strong>.</li>
			<li>Premi l'icona del <strong>QR code</strong> in alto e inquadra il codice qui accanto, poi conferma con <strong>OK</strong>.</li>
			<li>Accedi con il tuo utente del portale (Impostazioni &rarr; Accedi).</li>
		</ol>
		<div class="clear"></div>
	</div>

	<div class="box">
		<h3>Stai leggendo questa pagina dall'iPhone?</h3>
		<p>Non puoi inquadrare lo schermo che stai usando: copia la configurazione e incollala.</p>
		<p><button type="button" class="bottone" onclick="Fla_Copia()">Copia la configurazione FortLink</button><span class="ok" id="flaOk">Copiata!</span></p>
		<p>Poi nell'app: <strong>Impostazioni &rarr; Server ID/Relay</strong>, icona <strong>Incolla</strong> (importa configurazione) e <strong>OK</strong>.</p>
	</div>

	<div class="box">
		<h3>Configurazione manuale</h3>
		<p>ID Server: <code>fortlink.infoservicelab.it</code><br>
		API Server: <code>https://fortlink.infoservicelab.it</code><br>
		Key: <code>VKrZNULB0xERO79HUApQDY6SYz4AoRuOGGF2F0a4+eQ=</code><br>
		Relay Server: lascia vuoto</p>
		<p style="font-size:12px;color:#566275;">Su Windows, Mac e Android usa invece FortLink dalla <a href="https://fortlink.infoservicelab.it/" target="_blank" rel="noopener">pagina di download</a>: &egrave; gi&agrave; configurato.</p>
	</div>
	</div>
	<script type="text/javascript">
	function Fla_Copia() {
		var c = "==QfiQXauIWYsV2YpZnclN3bm5WausmbpxGdy9mZv8iOzBHd0hmI6ISawFmIsISPRV2K0EGMGJjRHd0T1J1bBRjeZNlNZRUUwFUVIlzNPJVR4BjQMVlTaJ3SWJiOikXZrJCLiQXauIWYsV2YpZnclN3bm5WausmbpxGdy9mZiojI0N3boJye";
		function fatto() { document.getElementById("flaOk").style.display = "inline"; }
		function vecchio() { var t = document.createElement("textarea"); t.value = c; document.body.appendChild(t); t.select(); try { document.execCommand("copy"); fatto(); } catch (e) { prompt("Copia questo testo:", c); } document.body.removeChild(t); }
		if (navigator.clipboard && window.isSecureContext) { navigator.clipboard.writeText(c).then(fatto, vecchio); } else { vecchio(); }
	}
	</script>
	<%
End Sub
%>
