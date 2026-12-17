<script setup>
import PublicInfoLayout from './PublicInfoLayout.vue'
import { COMPANY } from '../../seo/site'
</script>

<template>
  <PublicInfoLayout title="Privacy policy" lede="What AI Billing keeps, why it keeps it, and what you can ask us to do with it. Last updated 17 December 2026.">
    <h2>Who we are</h2>
    <p>
      AI Billing is GST billing and point of sale software for Indian shops, offered on the web, as an Android app and as a Windows offline edition<template v-if="COMPANY.legalName">, by {{ COMPANY.legalName }}</template>.
      In this policy, "we" means the AI Billing team and "you" means the shop owner or staff member using the software.
    </p>

    <h2>What we keep</h2>
    <ul>
      <li><b>Your account:</b> your name, email address, mobile number and password. Passwords are stored only as a one-way hash, so nobody at AI Billing can read them.</li>
      <li><b>Your business details:</b> what you enter in Settings, such as shop name, address, GSTIN, PAN, bank and UPI details and logo, so they can be printed on your bills.</li>
      <li><b>Your business records:</b> the invoices, quotes, payments, products, stock, purchases, expenses, customers, suppliers, staff and payroll records you create.</li>
      <li><b>Your customers' details:</b> the names, phone numbers, addresses and GSTINs you enter for your customers. You decide what to enter, and you are responsible for having their permission where the law asks for it.</li>
      <li><b>An activity log:</b> which user did what in your account and when, with the IP address it came from, so owners can see changes and we can investigate problems.</li>
      <li><b>Offline licence events:</b> when the Windows offline edition is activated, we record the activation, the IP address and the browser or device description.</li>
    </ul>

    <h2>Where it is kept</h2>
    <p>On the web and Android app, your records are stored on our servers so you and your staff can reach them from any device. The Android app also keeps some data on the phone so it can keep working.</p>
    <p>With the Windows offline edition, your business records stay in a database on your own PC. We only receive what is needed to activate and check your licence. Backups you make stay wherever you save them.</p>

    <h2>Why we use it</h2>
    <ul>
      <li>To run the software for you: making bills, keeping stock, preparing reports and GST return files.</li>
      <li>To keep your account secure and to look into errors or misuse.</li>
      <li>To send messages you ask for, such as staff invitations and password emails.</li>
    </ul>
    <p>We don't sell your data, we don't show advertising in the software, and we don't use your business records for marketing.</p>

    <h2>Who else sees it</h2>
    <p>Your data is seen only by the users you add to your business and, when needed to support you or fix a problem, by the AI Billing team. Our hosting provider stores it for us. The website loads its fonts from Google Fonts, which means Google receives your IP address when a page loads. When you share a bill on WhatsApp, the message goes through WhatsApp under WhatsApp's own terms.</p>

    <h2>Your choices</h2>
    <ul>
      <li>You can edit your business details and records at any time, and export reports as CSV files.</li>
      <li>You can ask us to export or delete your business's data. GST rules require businesses to keep their records for several years, so please keep your own copy before asking for deletion.</li>
      <li>Owners can remove staff users and change what each role can see.</li>
    </ul>

    <h2>Keeping it safe</h2>
    <p>Each business's data is kept separate, access is limited by user role, and the website uses an encrypted connection. No system is perfectly secure, so please use a strong password and don't share your login.</p>

    <h2>Changes and contact</h2>
    <p>If we change this policy, we will update the date at the top of this page. For any privacy question or request, <template v-if="COMPANY.email">email <a :href="`mailto:${COMPANY.email}`">{{ COMPANY.email }}</a> or </template>use the details on our <a href="/contact">contact page</a>.</p>
  </PublicInfoLayout>
</template>
