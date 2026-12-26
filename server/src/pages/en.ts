import { html } from "hono/html";
import type { PageTexts } from "./types.ts";

const binding = html`<p><i>This is a translation. The <a href="?lang=de">German version</a> is legally binding, unless the mandatory law of your country says otherwise.</i></p>`;

export const en: PageTexts = {
  titles: {
    hilfe: "Help",
    regeln: "Community rules",
    nutzungsbedingungen: "Terms of use",
    datenschutz: "Privacy",
    impressum: "Legal notice",
  },
  links: { hilfe: "Help", regeln: "Rules", nutzungsbedingungen: "Terms of use", datenschutz: "Privacy", impressum: "Legal notice" },
  missing: "(details to follow)",
  email: "Email",
  hilfe: ({ mail }) => html`
    <p>Write to us at ${mail}. We reply as quickly as we can. For reports from the chat, that is usually within 24 hours.</p>
    <h2>Someone is misbehaving</h2>
    <p>Open the chat in the duel and tap the three dots at the top. You can report and block there. To report a single message, press and hold it.</p>
    <h2>A question is wrong</h2>
    <p>In a duel, tap “Report question” after answering, or send us an email.</p>
    <h2>Restoring your purchase</h2>
    <p>Open the settings in the app and tap “Restore purchase”. You need the same Apple Account you used for the purchase.</p>
    <h2>Refunds and withdrawal</h2>
    <p>You buy the full version from Apple. That is why Apple also handles withdrawals and refunds: <a href="https://reportaproblem.apple.com">reportaproblem.apple.com</a>. After a refund, the terms of the free trial apply again.</p>
    <h2>For parents</h2>
    <p>Anyone can play against the Kraken without an account. Duels against people are for ages 13 and up, and under 16 only with your consent. Free chat with random opponents is only possible from age 16. Younger players can also chat freely with friends they invited with a code. You can turn off chat in the settings. You can allow or block purchases on the iPhone under “Screen Time” and with “Ask to Buy”. Write to us if you want us to delete your child’s account.</p>
    <h2>Changing your age</h2>
    <p>Have you turned 16, or did you make a typo? Write to us from the email address of your account.</p>
    <h2>Deleting your account</h2>
    <p>Open “My account” and tap “Delete account”. This takes effect immediately.</p>`,
  impressum: ({ mail, operator }) => html`
    ${operator}
    <h2>Point of contact under Art. 11 and 12 of the Digital Services Act</h2>
    <p>Authorities and users can reach us directly at ${mail}, in German or English. A human will reply.</p>
    <h2>Reporting illegal content</h2>
    <p>In the app, using the three dots in the duel and in the chat, or by email to the same address.</p>`,
  nutzungsbedingungen: ({ operator }) => html`
    <p>Version of 25 December 2026</p>
    ${binding}
    <h2>What this is about</h2>
    <p>These terms apply to your account, duels and chat in the Quizkrake app. Your contracting party is:</p>
    ${operator}
    <h2>Who can take part</h2>
    <p>Duels against people are for ages 13 and up. If you are under 16, you need your parents’ consent. Please give your correct age, because it determines who can write to you. Each person may have only one account.</p>
    <h2>What is free and what is not</h2>
    <p>You can try Quizkrake free for 3 days. This includes 5 duels against people and 5 games against the computer. Once the 3 days are over or the games are used up, you need the full version for further duels and games against the computer. You can always finish games you have started. The trial is available once, ends by itself and costs nothing. You pay for the full version once; there is no subscription. You see the price before you buy. Sale, payment, withdrawal and refunds are handled by Apple. Your statutory rights in case of defects remain unaffected.</p>
    <h2>Playing fair</h2>
    <p>The <a href="/regeln?lang=en">community rules</a> apply. Cheating tools, multiple accounts to collect free duels and attacks on the service are also not allowed.</p>
    <h2>Your messages</h2>
    <p>You are responsible for your own messages. We store them and show them to your opponent. An automatic filter rejects offensive words, links, email addresses and phone numbers.</p>
    <h2>Reports and suspensions</h2>
    <p>Reported content is reviewed by a human. In case of violations we can delete messages, reset names, exclude you from chat or block your account from duels. In doing so we consider how serious the violation was and whether it was repeated. You receive an explanation by email and can object. We will then review the case again. If someone constantly submits obviously unfounded reports, we can put their reports on hold for a while.</p>
    <h2>Availability</h2>
    <p>We do our best, but cannot promise uninterrupted service. If we want to end duels permanently, we will announce this in the app at least 3 months in advance. Your statutory rights remain unaffected.</p>
    <h2>Liability</h2>
    <p>We have unlimited liability for intent and gross negligence, for injury to life, body and health, and under the German Product Liability Act. In cases of simple negligence we are only liable if we breach an obligation whose fulfilment you may rely on, and only for typical, foreseeable damage.</p>
    <h2>Ending the contract</h2>
    <p>You can delete your account at any time in the app under “My account”. This ends the contract. You can restore your purchase with a new account. We can terminate the contract with 4 weeks’ notice, or immediately in case of serious violations.</p>
    <h2>Changes</h2>
    <p>If we change these terms, we will ask for your consent in the app. If you do not agree, you cannot start new duels and can delete your account at any time.</p>
    <h2>Law and disputes</h2>
    <p>German law applies. Mandatory consumer rights of the country you live in remain in force. We do not take part in proceedings before a consumer arbitration board and are not obliged to do so.</p>`,
  regeln: ({ mail }) => html`
    <p>Anyone who plays against or writes to people follows these rules. We do not tolerate offensive content or harassment.</p>
    <ul>
      <li>No insults, threats or hate speech</li>
      <li>No sexual content and no advances the other person has not agreed to</li>
      <li>No advertising, links, phone numbers or addresses</li>
      <li>No private information about others</li>
      <li>No using someone else’s name and no names that hurt others</li>
    </ul>
    <h2>What happens in case of violations</h2>
    <p>Every message and every player can be reported. A human reviews reports, usually within 24 hours. We delete violations, reset names and exclude players from chat or from duels altogether. Both sides receive the result by email.</p>
    <p>Don’t agree with a suspension? Write to ${mail}.</p>`,
  datenschutz: ({ mail, operator }) => html`
    <p>Last updated: 25 December 2026</p>
    ${binding}
    <h2>Controller</h2>${operator}
    <h2>In short</h2>
    <p>You play against the Kraken without an account. Your progress and statistics then stay on your device. For duels against people we only store what is needed. There is no advertising and no tracking.</p>
    <h2>What we store for duels</h2>
    <ul>
      <li><b>Account:</b> your email address. If you sign in with Apple, this can be a forwarding address created by Apple. Also an identifier and, with Apple, a key we use to disconnect the link when you delete your account.</li>
      <li><b>Sign-ins:</b> time, IP address and type of device, to detect abuse</li>
      <li><b>Consents:</b> when you accepted which version of the terms of use and when you gave details about occupation and gender</li>
      <li><b>Profile:</b> player name, age group, interests, favourite topics, the language of your app and, from age 16, also occupation, gender and preferred opponents. For occupation and gender you can choose “Prefer not to say”. In countries that require an age check, the app asks your iPhone for your age range. We only store your age group and whether you may send quick messages only because you are a minor.</li>
      <li><b>Duels:</b> questions, answers, results and deadlines</li>
      <li><b>Chat:</b> your messages. You and your opponent can read them. If a message is reported, we see it too.</li>
      <li><b>Notifications:</b> an identifier of your device from Apple, if you allow notifications</li>
      <li><b>Purchase:</b> Apple’s purchase number and whether the purchase was refunded. We do not receive payment details.</li>
      <li><b>Reports and suspensions:</b> reason, an excerpt of the reported content and the decision</li>
    </ul>
    <p>Only email address, player name and age group are required. Without them there are no duels. All other details are up to you.</p>
    <h2>What other players see</h2>
    <p>Your opponent sees your player name, your answers after finishing their own round, and your messages. They only see your occupation and gender if you share them. The home round is based on your interests and your shared occupation, so your opponent may be able to guess them. Anyone looking for opponents of a specific gender only meets players who have shared theirs.</p>
    <h2>Why and on what legal basis</h2>
    <ul>
      <li>We need account, duels, chat and purchase to provide the game to you (Art. 6(1)(b) GDPR).</li>
      <li>Details about occupation, gender and interests, sharing them, and notifications are based on your consent (Art. 6(1)(a)). You can change them at any time in your profile or in the settings. This then applies for the future.</li>
      <li>Protection against abuse and the security of the service are our legitimate interest (Art. 6(1)(f)).</li>
      <li>We process reports because the law requires it (Art. 6(1)(c) together with the Digital Services Act).</li>
    </ul>
    <p>Suspensions are always decided by a human. Only the word filter automatically rejects individual messages and names.</p>
    <h2>Who helps us</h2>
    <ul>
      <li><b>Cloudflare</b> (USA) runs the server and database. The database is located in the EU.</li>
      <li><b>Resend</b> (USA) sends our emails and stores them for up to 30 days.</li>
      <li><b>Apple</b> handles “Sign in with Apple” and purchases and delivers notifications. Apple itself is responsible for this.</li>
    </ul>
    <p>For transfers to the USA we rely on the adequacy decision for the EU-US Data Privacy Framework, where the provider takes part in it, and on standard contractual clauses of the European Commission. We will send you a copy on request. We do not sell data.</p>
    <h2>How long</h2>
    <ul>
      <li>Messages: up to 30 days after the end of the duel</li>
      <li>Account, profile and duels: until you delete your account</li>
      <li>Sign-ins: until you sign out, otherwise 60 days after last use</li>
      <li>Reports: about 6 months</li>
      <li>Check value of your email address to protect against email floods: one day</li>
      <li>Technical error logs: up to 7 days</li>
    </ul>
    <p>When you delete your account in the app, we immediately delete your account, profile, messages and purchase link. Only answers without your name remain in your opponents’ duels. The data is still contained in database backups for up to 30 days. If your account was suspended, we keep a check value of your sign-in for 12 months so that the suspension remains in place. Your email address cannot be read from it.</p>
    <h2>Your rights</h2>
    <p>You can request access, correction, deletion, restriction and transfer of your data, withdraw consent and object to processing based on legitimate interest. To do so, write to ${mail}. You can also complain to a data protection authority, for example where you live. In Switzerland this is the FDPIC, in Austria the data protection authority in Vienna.</p>
    <h2>Age</h2>
    <p>Duels against people are for ages 13 and up, under 16 with parental consent. For players under 16 we store neither occupation nor gender. Choosing opponents by gender and free chat with random opponents are for ages 16 and up. Friends who invited each other with a code can also chat freely when younger.</p>`,
};
