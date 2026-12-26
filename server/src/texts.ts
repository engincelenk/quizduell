import type { Language } from "./language.ts";

type Name = string | null;

/** Alles, was der Server selbst an Spieler schreibt: E-Mails, Mitteilungen und der Testgegner. */
export interface Texts {
  loginMail: (code: string) => { subject: string; body: string };
  testOpponent: string;
  testMessage: string;
  push: Record<"won" | "lost" | "draw" | "yourTurn" | "message" | "joined" | "expired" | "reminder", (name: Name) => string>;
  moderation: {
    reporterSubject: string;
    reportedSubject: string;
    thanks: string;
    noViolation: string;
    acted: string;
    notices: Record<"loeschen" | "name" | "chat" | "alles" | "aufheben", string>;
    reasons: Record<string, string>;
    cause: (reason: string, excerpt: string) => string;
    appeal: (contact: string | undefined) => string;
  };
}

const de: Texts = {
  loginMail: (code) => ({
    subject: `${code} ist dein Code für Quizkrake`,
    body: `Dein Anmeldecode lautet: ${code}\n\nEr gilt 10 Minuten. Du wolltest dich nicht anmelden? Dann ignoriere diese E-Mail.`,
  }),
  testOpponent: "Testgegner Computer",
  testMessage: "Ich bin der Testgegner, also ein Computer. Melden und Blockieren kannst du an mir ausprobieren.",
  push: {
    won: () => "Du hast gewonnen! Schau dir das Ergebnis an.",
    lost: (name) => `${name ?? "Dein Gegner"} hat gewonnen! Schau dir das Ergebnis an.`,
    draw: () => "Unentschieden! Schau dir das Ergebnis an.",
    yourTurn: (name) => (name ? `Du bist dran gegen ${name}.` : "Du bist dran."),
    message: (name) => `${name ?? "Dein Gegner"} hat dir geschrieben.`,
    joined: (name) => `${name ?? "Jemand"} spielt jetzt gegen dich.`,
    expired: (name) => `${name ?? "Dein Gegner"} hat nicht gespielt. Du hast gewonnen!`,
    reminder: (name) => `Deine Zeit gegen ${name ?? "deinen Gegner"} läuft bald ab.`,
  },
  moderation: {
    reporterSubject: "Deine Meldung bei Quizkrake",
    reportedSubject: "Dein Konto bei Quizkrake",
    thanks: "Danke für deine Meldung. Ein Mensch hat sie geprüft.",
    noViolation: "Wir haben keinen Verstoß gegen unsere Regeln gefunden.",
    acted: "Du hattest recht, wir haben eingegriffen.",
    notices: {
      loeschen: "Wir haben eine deiner Nachrichten gelöscht.",
      name: "Wir haben deinen Spielernamen zurückgesetzt. Du kannst dir im Profil einen neuen aussuchen.",
      chat: "Wir haben dich vom Chat ausgeschlossen. Spielen kannst du weiterhin.",
      alles: "Wir haben dein Konto für Duelle gesperrt.",
      aufheben: "Wir haben deine Sperre aufgehoben.",
    },
    reasons: {
      beleidigung: "Beleidigung oder Hetze", belaestigung: "Belästigung", sexuell: "sexuelle Inhalte",
      gewalt: "Drohung oder Gewalt", werbung: "Werbung", sonstiges: "Sonstiges",
    },
    cause: (reason, excerpt) =>
      `Anlass war die Meldung eines anderen Spielers (Grund: ${reason}). Es ging um:\n„${excerpt}“\n\nDas verstößt gegen unsere Regeln für das Miteinander und die Nutzungsbedingungen. Entschieden hat ein Mensch.`,
    appeal: (contact) =>
      `Du bist nicht einverstanden? Antworte an ${contact ?? "die Adresse im Impressum"}, dann prüft ein Mensch den Fall noch einmal. Der Rechtsweg steht dir außerdem offen.`,
  },
};

const en: Texts = {
  loginMail: (code) => ({
    subject: `${code} is your Quizkrake code`,
    body: `Your sign-in code is: ${code}\n\nIt is valid for 10 minutes. Didn’t try to sign in? Then just ignore this email.`,
  }),
  testOpponent: "Test opponent (computer)",
  testMessage: "I’m the test opponent, so I’m a computer. Feel free to try reporting and blocking on me.",
  push: {
    won: () => "You won! Take a look at the result.",
    lost: (name) => `${name ?? "Your opponent"} won! Take a look at the result.`,
    draw: () => "It’s a draw! Take a look at the result.",
    yourTurn: (name) => (name ? `It’s your turn against ${name}.` : "It’s your turn."),
    message: (name) => `${name ?? "Your opponent"} sent you a message.`,
    joined: (name) => `${name ?? "Someone"} is now playing against you.`,
    expired: (name) => `${name ?? "Your opponent"} didn’t play in time. You won!`,
    reminder: (name) => `Your time against ${name ?? "your opponent"} is running out.`,
  },
  moderation: {
    reporterSubject: "Your report on Quizkrake",
    reportedSubject: "Your Quizkrake account",
    thanks: "Thank you for your report. A human has reviewed it.",
    noViolation: "We found no violation of our rules.",
    acted: "You were right, and we have taken action.",
    notices: {
      loeschen: "We have deleted one of your messages.",
      name: "We have reset your player name. You can choose a new one in your profile.",
      chat: "We have excluded you from chat. You can still play.",
      alles: "We have blocked your account from duels.",
      aufheben: "We have lifted your suspension.",
    },
    reasons: {
      beleidigung: "insults or hate speech", belaestigung: "harassment", sexuell: "sexual content",
      gewalt: "threats or violence", werbung: "advertising", sonstiges: "other",
    },
    cause: (reason, excerpt) =>
      `This follows a report by another player (reason: ${reason}). It was about:\n“${excerpt}”\n\nThis violates our community rules and terms of use. The decision was made by a human.`,
    appeal: (contact) =>
      `Don’t agree? Reply to ${contact ?? "the address in our legal notice"} and a human will review the case again. You can also take legal action.`,
  },
};

const es: Texts = {
  loginMail: (code) => ({
    subject: `${code} es tu código de Quizkrake`,
    body: `Tu código de acceso es: ${code}\n\nEs válido durante 10 minutos. ¿No has intentado iniciar sesión? Entonces ignora este correo.`,
  }),
  testOpponent: "Rival de prueba (ordenador)",
  testMessage: "Soy el rival de prueba, es decir, un ordenador. Conmigo puedes probar a denunciar y bloquear.",
  push: {
    won: () => "¡Has ganado! Mira el resultado.",
    lost: (name) => `¡Ha ganado ${name ?? "tu rival"}! Mira el resultado.`,
    draw: () => "¡Empate! Mira el resultado.",
    yourTurn: (name) => (name ? `Te toca jugar contra ${name}.` : "Te toca jugar."),
    message: (name) => `${name ?? "Tu rival"} te ha escrito.`,
    joined: (name) => `${name ?? "Alguien"} juega ahora contra ti.`,
    expired: (name) => `${name ?? "Tu rival"} no ha jugado a tiempo. ¡Has ganado!`,
    reminder: (name) => `Se te acaba el tiempo contra ${name ?? "tu rival"}.`,
  },
  moderation: {
    reporterSubject: "Tu denuncia en Quizkrake",
    reportedSubject: "Tu cuenta de Quizkrake",
    thanks: "Gracias por tu denuncia. Una persona la ha revisado.",
    noViolation: "No hemos encontrado ninguna infracción de nuestras reglas.",
    acted: "Tenías razón y hemos tomado medidas.",
    notices: {
      loeschen: "Hemos eliminado uno de tus mensajes.",
      name: "Hemos restablecido tu nombre de jugador. Puedes elegir otro en tu perfil.",
      chat: "Te hemos excluido del chat. Puedes seguir jugando.",
      alles: "Hemos bloqueado tu cuenta para los duelos.",
      aufheben: "Hemos levantado tu bloqueo.",
    },
    reasons: {
      beleidigung: "insultos o discurso de odio", belaestigung: "acoso", sexuell: "contenido sexual",
      gewalt: "amenazas o violencia", werbung: "publicidad", sonstiges: "otro",
    },
    cause: (reason, excerpt) =>
      `El motivo es la denuncia de otro jugador (motivo: ${reason}). Se trataba de:\n«${excerpt}»\n\nEsto infringe nuestras reglas de convivencia y las condiciones de uso. La decisión la ha tomado una persona.`,
    appeal: (contact) =>
      `¿No estás de acuerdo? Escribe a ${contact ?? "la dirección del aviso legal"} y una persona volverá a revisar el caso. También puedes acudir a la vía judicial.`,
  },
};

const tr: Texts = {
  loginMail: (code) => ({
    subject: `Quizkrake kodun: ${code}`,
    body: `Giriş kodun: ${code}\n\nKod 10 dakika geçerlidir. Giriş yapmak istemediysen bu e-postayı dikkate alma.`,
  }),
  testOpponent: "Test rakibi (bilgisayar)",
  testMessage: "Ben test rakibiyim, yani bir bilgisayarım. Bildirmeyi ve engellemeyi benim üzerimde deneyebilirsin.",
  push: {
    won: () => "Kazandın! Sonuca göz at.",
    lost: (name) => `Kazanan: ${name ?? "rakibin"}! Sonuca göz at.`,
    draw: () => "Berabere! Sonuca göz at.",
    yourTurn: (name) => (name ? `Sıra sende. Rakibin: ${name}.` : "Sıra sende."),
    message: (name) => `${name ?? "Rakibin"} sana mesaj gönderdi.`,
    joined: (name) => `${name ?? "Biri"} artık sana karşı oynuyor.`,
    expired: (name) => `${name ?? "Rakibin"} zamanında oynamadı. Kazandın!`,
    reminder: (name) => (name ? `Süren dolmak üzere. Rakibin: ${name}.` : "Düelloda süren dolmak üzere."),
  },
  moderation: {
    reporterSubject: "Quizkrake bildirimin",
    reportedSubject: "Quizkrake hesabın",
    thanks: "Bildirimin için teşekkürler. Bir insan bildirimini inceledi.",
    noViolation: "Kurallarımıza aykırı bir durum bulmadık.",
    acted: "Haklıydın, gerekeni yaptık.",
    notices: {
      loeschen: "Mesajlarından birini sildik.",
      name: "Oyuncu adını sıfırladık. Profilinden yeni bir ad seçebilirsin.",
      chat: "Seni sohbetten çıkardık. Oynamaya devam edebilirsin.",
      alles: "Hesabını düellolara kapattık.",
      aufheben: "Engelini kaldırdık.",
    },
    reasons: {
      beleidigung: "hakaret veya nefret söylemi", belaestigung: "taciz", sexuell: "cinsel içerik",
      gewalt: "tehdit veya şiddet", werbung: "reklam", sonstiges: "diğer",
    },
    cause: (reason, excerpt) =>
      `Bunun nedeni başka bir oyuncunun bildirimi (neden: ${reason}). Konu şuydu:\n“${excerpt}”\n\nBu, topluluk kurallarımıza ve kullanım koşullarımıza aykırı. Kararı bir insan verdi.`,
    appeal: (contact) =>
      `Karara katılmıyor musun? ${contact ?? "Künyedeki adres"} üzerinden bize yaz, bir insan durumu yeniden incelesin. Ayrıca yargı yoluna da başvurabilirsin.`,
  },
};

const ar: Texts = {
  loginMail: (code) => ({
    subject: `رمزك في Quizkrake هو ${code}`,
    body: `رمز تسجيل الدخول: ${code}\n\nالرمز صالح لمدة 10 دقائق. لم تحاول تسجيل الدخول؟ إذن تجاهل هذه الرسالة.`,
  }),
  testOpponent: "خصم تجريبي (حاسوب)",
  testMessage: "أنا الخصم التجريبي، أي أنني حاسوب. يمكنك تجربة الإبلاغ والحظر معي.",
  push: {
    won: () => "لقد فزت! ألقِ نظرة على النتيجة.",
    lost: (name) => `الفائز: ${name ?? "خصمك"}! ألقِ نظرة على النتيجة.`,
    draw: () => "تعادل! ألقِ نظرة على النتيجة.",
    yourTurn: (name) => (name ? `حان دورك ضد ${name}.` : "حان دورك."),
    message: (name) => `رسالة جديدة من ${name ?? "خصمك"}.`,
    joined: (name) => (name ? `انضم خصم إلى مبارزتك: ${name}.` : "انضم خصم إلى مبارزتك."),
    expired: () => "انتهى وقت خصمك دون أن يلعب. لقد فزت!",
    reminder: (name) => `وقتك ضد ${name ?? "خصمك"} على وشك الانتهاء.`,
  },
  moderation: {
    reporterSubject: "بلاغك في Quizkrake",
    reportedSubject: "حسابك في Quizkrake",
    thanks: "شكرًا على بلاغك. لقد راجعه إنسان.",
    noViolation: "لم نجد أي مخالفة لقواعدنا.",
    acted: "كنت على حق، وقد اتخذنا إجراءً.",
    notices: {
      loeschen: "لقد حذفنا إحدى رسائلك.",
      name: "لقد أعدنا تعيين اسم اللاعب الخاص بك. يمكنك اختيار اسم جديد في ملفك الشخصي.",
      chat: "لقد استبعدناك من الدردشة. ما زال بإمكانك اللعب.",
      alles: "لقد حظرنا حسابك من المبارزات.",
      aufheben: "لقد رفعنا الحظر عنك.",
    },
    reasons: {
      beleidigung: "إهانة أو خطاب كراهية", belaestigung: "تحرش أو مضايقة", sexuell: "محتوى جنسي",
      gewalt: "تهديد أو عنف", werbung: "إعلانات", sonstiges: "سبب آخر",
    },
    cause: (reason, excerpt) =>
      `السبب هو بلاغ من لاعب آخر (السبب: ${reason}). وكان الأمر يتعلق بما يلي:\n«${excerpt}»\n\nهذا يخالف قواعد السلوك وشروط الاستخدام. اتخذ القرارَ إنسان.`,
    appeal: (contact) =>
      `لا توافق على القرار؟ راسلنا على ${contact ?? "العنوان المذكور في البيانات القانونية"} وسيراجع إنسان الحالة مرة أخرى. ويحق لك أيضًا اللجوء إلى القضاء.`,
  },
};

export const texts: Record<Language, Texts> = { de, en, es, tr, ar };
