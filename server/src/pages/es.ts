import { html } from "hono/html";
import type { PageTexts } from "./types.ts";

const binding = html`<p><i>Esto es una traducción. La <a href="?lang=de">versión alemana</a> es la jurídicamente vinculante, salvo que la legislación imperativa de tu país disponga otra cosa.</i></p>`;

export const es: PageTexts = {
  titles: {
    hilfe: "Ayuda",
    regeln: "Reglas de convivencia",
    nutzungsbedingungen: "Condiciones de uso",
    datenschutz: "Privacidad",
    impressum: "Aviso legal",
  },
  links: { hilfe: "Ayuda", regeln: "Reglas", nutzungsbedingungen: "Condiciones de uso", datenschutz: "Privacidad", impressum: "Aviso legal" },
  missing: "(datos pendientes)",
  email: "Correo electrónico",
  hilfe: ({ mail }) => html`
    <p>Escríbenos a ${mail}. Respondemos lo antes posible; a las denuncias del chat, normalmente en un plazo de 24 horas.</p>
    <h2>Alguien se comporta mal</h2>
    <p>Abre el chat del duelo y toca los tres puntos de arriba. Ahí puedes denunciar y bloquear. Para denunciar un solo mensaje, mantenlo pulsado.</p>
    <h2>Una pregunta es incorrecta</h2>
    <p>En el duelo, toca «Denunciar pregunta» después de responder o envíanos un correo.</p>
    <h2>Restaurar la compra</h2>
    <p>Abre los ajustes de la app y toca «Restaurar compra». Necesitas la misma cuenta de Apple con la que compraste.</p>
    <h2>Reembolso o desistimiento</h2>
    <p>La versión completa se la compras a Apple. Por eso Apple gestiona también el desistimiento y los reembolsos: <a href="https://reportaproblem.apple.com">reportaproblem.apple.com</a>. Tras un reembolso vuelven a aplicarse las condiciones de la prueba gratuita.</p>
    <h2>Para madres y padres</h2>
    <p>Contra el Kraken puede jugar cualquiera sin cuenta. Los duelos contra personas son a partir de 13 años y, por debajo de los 16, solo con vuestro consentimiento. El chat libre con rivales al azar solo es posible a partir de 16 años. Con amigos invitados mediante un código también pueden escribir libremente los más jóvenes. Podéis desactivar el chat en los ajustes. Las compras se permiten o bloquean en el iPhone en «Tiempo de uso» y con «Solicitar la compra». Escribidnos si queréis que eliminemos la cuenta de vuestro hijo o hija.</p>
    <h2>Cambiar la edad</h2>
    <p>¿Ya has cumplido 16 años o te equivocaste al escribir? Escríbenos desde la dirección de correo de tu cuenta.</p>
    <h2>Eliminar la cuenta</h2>
    <p>Abre «Mi cuenta» y toca «Eliminar cuenta». Tiene efecto inmediato.</p>`,
  impressum: ({ mail, operator }) => html`
    ${operator}
    <h2>Punto de contacto según los art. 11 y 12 del Reglamento de Servicios Digitales</h2>
    <p>Las autoridades y los usuarios pueden contactarnos directamente en ${mail}, en alemán o inglés. Responde una persona.</p>
    <h2>Denunciar contenidos ilícitos</h2>
    <p>En la app, mediante los tres puntos del duelo y del chat, o por correo a la misma dirección.</p>`,
  nutzungsbedingungen: ({ operator }) => html`
    <p>Versión del 25 de diciembre de 2026</p>
    ${binding}
    <h2>De qué se trata</h2>
    <p>Estas condiciones se aplican a la cuenta, los duelos y el chat de la app Quizkrake. Tu parte contratante es:</p>
    ${operator}
    <h2>Quién puede participar</h2>
    <p>Los duelos contra personas son a partir de 13 años. Si tienes menos de 16, necesitas el consentimiento de tus padres. Indica tu edad correcta, porque de ella depende quién puede escribirte. Cada persona puede tener una sola cuenta.</p>
    <h2>Qué es gratis y qué no</h2>
    <p>Puedes probar Quizkrake gratis durante 3 días. La prueba incluye 5 duelos contra personas y 5 partidas contra el ordenador. Cuando pasen los 3 días o se acaben las partidas, necesitas la versión completa para más duelos y partidas contra el ordenador. Siempre puedes terminar las partidas empezadas. La prueba se ofrece una sola vez, termina por sí sola y no cuesta nada. La versión completa la pagas una sola vez, no hay suscripción. Ves el precio antes de comprar. La venta, el pago, el desistimiento y los reembolsos los gestiona Apple. Tus derechos legales en caso de defectos no se ven afectados.</p>
    <h2>Juego limpio</h2>
    <p>Se aplican las <a href="/regeln?lang=es">reglas de convivencia</a>. Tampoco se permiten programas para hacer trampas, varias cuentas para acumular duelos gratuitos ni ataques al servicio.</p>
    <h2>Tus mensajes</h2>
    <p>Eres responsable de tus propios mensajes. Los guardamos y se los mostramos a tu rival. Un filtro automático rechaza palabras ofensivas, enlaces, direcciones de correo y números de teléfono.</p>
    <h2>Denuncias y bloqueos</h2>
    <p>Una persona revisa los contenidos denunciados. En caso de infracción podemos eliminar mensajes, restablecer nombres, excluirte del chat o bloquear tu cuenta para los duelos. Para ello valoramos la gravedad de la infracción y si se repite. Recibes una explicación por correo y puedes oponerte. Entonces volveremos a revisar el caso. Si alguien denuncia constantemente sin motivo evidente, podemos aplazar temporalmente sus denuncias.</p>
    <h2>Disponibilidad</h2>
    <p>Nos esforzamos, pero no podemos prometer un servicio sin interrupciones. Si queremos poner fin a los duelos de forma definitiva, lo anunciaremos en la app con al menos 3 meses de antelación. Tus derechos legales no se ven afectados.</p>
    <h2>Responsabilidad</h2>
    <p>Respondemos sin límite en caso de dolo y negligencia grave, de daños a la vida, la integridad física y la salud, y conforme a la ley alemana de responsabilidad por productos. En caso de negligencia leve solo respondemos si incumplimos una obligación en cuyo cumplimiento puedes confiar, y solo por el daño típico y previsible.</p>
    <h2>Finalización</h2>
    <p>Puedes eliminar tu cuenta en cualquier momento en la app, en «Mi cuenta». Con ello termina el contrato. Puedes restaurar la compra con una cuenta nueva. Nosotros podemos rescindir el contrato con un preaviso de 4 semanas y, en caso de infracciones graves, de inmediato.</p>
    <h2>Cambios</h2>
    <p>Si cambiamos estas condiciones, te pediremos tu consentimiento en la app. Si no aceptas, no podrás empezar nuevos duelos y podrás eliminar tu cuenta en cualquier momento.</p>
    <h2>Derecho aplicable y conflictos</h2>
    <p>Se aplica el derecho alemán. Se mantienen los derechos imperativos de los consumidores del país en el que vives. No participamos en procedimientos ante una entidad de resolución de litigios de consumo ni estamos obligados a ello.</p>`,
  regeln: ({ mail }) => html`
    <p>Quien juega o escribe a otras personas cumple estas reglas. No toleramos contenidos ofensivos ni acoso.</p>
    <ul>
      <li>Nada de insultos, amenazas ni discurso de odio</li>
      <li>Nada de contenido sexual ni insinuaciones que la otra persona no haya aceptado</li>
      <li>Nada de publicidad, enlaces, números de teléfono ni direcciones</li>
      <li>Nada de datos privados de otras personas</li>
      <li>Nada de nombres ajenos ni nombres que hieran a otros</li>
    </ul>
    <h2>Qué pasa si se incumplen</h2>
    <p>Se puede denunciar cualquier mensaje y a cualquier jugador. Una persona lo revisa, normalmente en un plazo de 24 horas. Eliminamos las infracciones, restablecemos nombres y excluimos a jugadores del chat o por completo de los duelos. Ambas partes reciben el resultado por correo.</p>
    <p>¿No estás de acuerdo con un bloqueo? Escribe a ${mail}.</p>`,
  datenschutz: ({ mail, operator }) => html`
    <p>Actualizado: 25 de diciembre de 2026</p>
    ${binding}
    <h2>Responsable</h2>${operator}
    <h2>En pocas palabras</h2>
    <p>Contra el Kraken juegas sin cuenta. Tu partida y tus estadísticas se quedan entonces en tu dispositivo. Para los duelos contra personas solo guardamos lo necesario. No hay publicidad ni rastreo.</p>
    <h2>Qué guardamos para los duelos</h2>
    <ul>
      <li><b>Cuenta:</b> tu dirección de correo. Si inicias sesión con Apple, puede ser una dirección de reenvío creada por Apple. También un identificador y, con Apple, una clave con la que cortamos la conexión al eliminar la cuenta.</li>
      <li><b>Inicios de sesión:</b> hora, dirección IP y tipo de dispositivo, para detectar abusos</li>
      <li><b>Consentimientos:</b> cuándo aceptaste qué versión de las condiciones de uso y cuándo indicaste profesión y género</li>
      <li><b>Perfil:</b> nombre de jugador, grupo de edad, intereses, temas favoritos, el idioma de tu app y, a partir de 16 años, también profesión, género y rival preferido. En profesión y género puedes elegir «Prefiero no decirlo». En los países que exigen comprobar la edad, la app pide a tu iPhone tu franja de edad. Solo guardamos tu grupo de edad y si únicamente puedes enviar mensajes rápidos por ser menor de edad.</li>
      <li><b>Duelos:</b> preguntas, respuestas, resultados y plazos</li>
      <li><b>Chat:</b> tus mensajes. Podéis leerlos tú y tu rival. Si se denuncia un mensaje, también lo vemos nosotros.</li>
      <li><b>Notificaciones:</b> un identificador de tu dispositivo de Apple, si permites las notificaciones</li>
      <li><b>Compra:</b> el número de compra de Apple y si se reembolsó. No recibimos datos de pago.</li>
      <li><b>Denuncias y bloqueos:</b> motivo, un extracto del contenido denunciado y la decisión</li>
    </ul>
    <p>Solo son obligatorios el correo, el nombre de jugador y el grupo de edad. Sin ellos no hay duelos. Todos los demás datos los decides tú.</p>
    <h2>Qué ven los demás jugadores</h2>
    <p>Tu rival ve tu nombre de jugador, tus respuestas después de su propia ronda y tus mensajes. La profesión y el género solo los ve si los compartes. La ronda en casa se basa en tus intereses y en la profesión compartida, así que tu rival podría deducirlos. Quien busca rivales de un género concreto solo encuentra a jugadores que lo han compartido.</p>
    <h2>Para qué y con qué base jurídica</h2>
    <ul>
      <li>Necesitamos la cuenta, los duelos, el chat y la compra para ofrecerte el juego (art. 6.1 b RGPD).</li>
      <li>Los datos de profesión, género e intereses, compartirlos y las notificaciones se basan en tu consentimiento (art. 6.1 a). Puedes cambiarlos en cualquier momento en el perfil o en los ajustes, con efecto para el futuro.</li>
      <li>La protección contra abusos y la seguridad del servicio son nuestro interés legítimo (art. 6.1 f).</li>
      <li>Tramitamos las denuncias porque la ley lo exige (art. 6.1 c junto con el Reglamento de Servicios Digitales).</li>
    </ul>
    <p>Los bloqueos siempre los decide una persona. De forma automática, solo el filtro de palabras rechaza mensajes y nombres concretos.</p>
    <h2>Quién nos ayuda</h2>
    <ul>
      <li><b>Cloudflare</b> (EE. UU.) gestiona el servidor y la base de datos. La base de datos está en la UE.</li>
      <li><b>Resend</b> (EE. UU.) envía nuestros correos y los guarda hasta 30 días.</li>
      <li><b>Apple</b> gestiona «Iniciar sesión con Apple» y la compra, y entrega las notificaciones. De ello es responsable la propia Apple.</li>
    </ul>
    <p>Para las transferencias a EE. UU. nos basamos en la decisión de adecuación sobre el Marco de Privacidad de Datos UE-EE. UU., si el proveedor participa en él, y en las cláusulas contractuales tipo de la Comisión Europea. Te enviamos una copia si la pides. No vendemos datos.</p>
    <h2>Durante cuánto tiempo</h2>
    <ul>
      <li>Mensajes: hasta 30 días después del final del duelo</li>
      <li>Cuenta, perfil y duelos: hasta que elimines tu cuenta</li>
      <li>Inicios de sesión: hasta que cierres sesión; si no, 60 días después del último uso</li>
      <li>Denuncias: unos 6 meses</li>
      <li>Valor de control de tu correo para evitar envíos masivos: un día</li>
      <li>Registros técnicos de errores: hasta 7 días</li>
    </ul>
    <p>Si eliminas tu cuenta en la app, borramos de inmediato la cuenta, el perfil, los mensajes y la vinculación de la compra. En los duelos de tus rivales solo quedan respuestas sin tu nombre. En las copias de seguridad de la base de datos, los datos permanecen hasta 30 días más. Si tu cuenta estaba bloqueada, conservamos durante 12 meses un valor de control de tu inicio de sesión para que el bloqueo se mantenga. De él no se puede deducir tu correo.</p>
    <h2>Tus derechos</h2>
    <p>Puedes solicitar el acceso, la rectificación, la supresión, la limitación y la portabilidad de tus datos, retirar un consentimiento y oponerte al tratamiento basado en el interés legítimo. Escribe para ello a ${mail}. También puedes reclamar ante una autoridad de protección de datos, por ejemplo la de tu lugar de residencia. En Suiza es el PFPDT y en Austria, la autoridad de protección de datos de Viena.</p>
    <h2>Edad</h2>
    <p>Los duelos contra personas son a partir de 13 años; por debajo de 16, con el consentimiento de los padres. De los jugadores menores de 16 años no guardamos ni profesión ni género. Elegir rivales por género y el chat libre con rivales al azar son a partir de 16 años. Entre amigos que se han invitado con un código, el chat libre es posible también antes.</p>`,
};
