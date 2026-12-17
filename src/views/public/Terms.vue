<script setup>
import PublicInfoLayout from './PublicInfoLayout.vue'
import { COMPANY } from '../../seo/site'
</script>

<template>
  <PublicInfoLayout title="Terms of use" lede="The terms for using AI Billing on the web, on Android and as the Windows offline edition. Last updated 17 December 2026.">
    <h2>Using AI Billing</h2>
    <p>
      AI Billing<template v-if="COMPANY.legalName"> is provided by {{ COMPANY.legalName }}. It</template> helps shops make GST bills, run a billing counter, keep stock and see reports.
      By creating an account or installing the software, you agree to these terms on behalf of your business.
    </p>

    <h2>Your account</h2>
    <ul>
      <li>Give correct details when you sign up, and keep your password private.</li>
      <li>You are responsible for what is done through your account, including by staff you add.</li>
      <li>Don't use AI Billing for anything unlawful, and don't try to reach other businesses' data or disrupt the service.</li>
    </ul>

    <h2>Your data and your GST filings</h2>
    <p>The records you enter belong to your business. We use them only to provide the software, as described in our <a href="/privacy">privacy policy</a>.</p>
    <p>AI Billing calculates tax from the rates, HSN/SAC codes and GSTINs you enter, and it prepares files such as GSTR-1 JSON for you to check. You remain responsible for the accuracy of your bills and for what you file with the GST portal. Please check your returns, or ask your tax adviser, before filing.</p>

    <h2>Free trial and paid plans</h2>
    <p>You can try AI Billing free. Paid plans, offline licences, the Counter Kit, extra devices and annual support are priced separately, and the price and what it covers are confirmed with you before you pay.</p>

    <h2>The Windows offline edition</h2>
    <ul>
      <li>An offline licence is for one PC. Activation needs internet once.</li>
      <li>Your records are kept on that PC, so take regular backups and keep a copy on a separate drive. We can't recover data from a PC that failed without a backup.</li>
      <li>Separate offline PCs don't share live stock. Use the web edition when several counters must see the same data.</li>
    </ul>

    <h2>The Android app</h2>
    <p>The Android app is installed from the APK on this website until it is listed on the Play Store. Each new build installs over the last one.</p>

    <h2>Availability and changes</h2>
    <p>We work to keep AI Billing available and correct, but we can't promise it will always be free of errors or interruptions. We improve the software over time and may change or remove features. If we make a change that seriously affects paid users, we will tell them first.</p>

    <h2>Limits on our responsibility</h2>
    <p>As far as the law allows, AI Billing is provided as it is, and we are not responsible for indirect losses such as lost profit or lost data that could have been restored from a backup. Nothing in these terms removes rights you have under Indian consumer law.</p>

    <h2>Ending your use</h2>
    <p>You can stop using AI Billing at any time and ask us to export your data first. We may suspend an account that breaks these terms, and we will tell you why.</p>

    <h2>Law and contact</h2>
    <p>These terms are governed by the laws of India. For any question about them, use the details on our <a href="/contact">contact page</a>.</p>
  </PublicInfoLayout>
</template>
