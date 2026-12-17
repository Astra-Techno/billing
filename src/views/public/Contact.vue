<script setup>
import PublicInfoLayout from './PublicInfoLayout.vue'
import { COMPANY } from '../../seo/site'

const phoneLink = COMPANY.phone ? `tel:${COMPANY.phone.replace(/[^+\d]/g, '')}` : ''
const whatsappLink = COMPANY.whatsapp ? `https://wa.me/${COMPANY.whatsapp.replace(/\D/g, '')}` : ''
const hasDirect = !!(COMPANY.email || COMPANY.phone || COMPANY.whatsapp || COMPANY.address)
</script>

<template>
  <PublicInfoLayout title="Contact AI Billing" lede="Questions about GST billing, the Android app, the Windows offline edition or the Counter Kit? Here is how to reach us.">
    <template v-if="hasDirect">
      <h2>Talk to us</h2>
      <ul>
        <li v-if="COMPANY.phone">Phone: <a :href="phoneLink">{{ COMPANY.phone }}</a></li>
        <li v-if="COMPANY.whatsapp">WhatsApp: <a :href="whatsappLink" rel="noopener">{{ COMPANY.whatsapp }}</a></li>
        <li v-if="COMPANY.email">Email: <a :href="`mailto:${COMPANY.email}`">{{ COMPANY.email }}</a></li>
        <li v-if="COMPANY.address">Address: {{ COMPANY.address }}</li>
      </ul>
      <p v-if="COMPANY.legalName">AI Billing is a product of {{ COMPANY.legalName }}.</p>
    </template>

    <h2>Try it first</h2>
    <p>The quickest way to see if AI Billing suits your shop is to <a href="/register">create a free account</a>, add a few items and make a sample bill. No payment is needed.</p>

    <h2>Counter Kit and offline licences</h2>
    <p>The Counter Kit comes with AI Billing Offline installed, an SC588 Bluetooth thermal printer, set-up and training. <template v-if="hasDirect">Ask us about it, or about an offline licence for another PC, using the details above.</template><template v-else>After you create a free account, ask us about it or about an offline licence for another PC.</template></p>

    <h2>Already a customer?</h2>
    <p>The <a href="/help">help guides</a> show each task step by step, from setting up GST to printing a thermal receipt. You can also <a href="/login">sign in</a> to your account.</p>
  </PublicInfoLayout>
</template>
