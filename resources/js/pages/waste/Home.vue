<script setup lang="ts">
import { Head, Link, usePage } from '@inertiajs/vue3';
import { ArrowRight, ChefHat, FileBarChart2, Lightbulb, Receipt, ScanLine, ShieldCheck, Trash2, Wallet } from 'lucide-vue-next';
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';

const { t } = useI18n();
const page = usePage<{ auth: { user: { name: string } } }>();
const firstName = computed(() => page.props.auth?.user?.name?.split(' ')[0] ?? 'there');

const greeting = computed(() => {
    const h = new Date().getHours();

    if (h < 12) {
        return t('home.greeting_morning');
    }

    if (h < 18) {
        return t('home.greeting_afternoon');
    }

    return t('home.greeting_evening');
});

const mainCards = [
    { href: '/app/receipts', icon: Receipt, title: 'home.receipts_title', desc: 'home.receipts_desc', from: '#059669', to: '#047857', shadow: 'rgba(5,150,105,0.28)' },
    { href: '/app/entries', icon: Trash2, title: 'home.waste_title', desc: 'home.waste_desc', from: '#0d9488', to: '#0f766e', shadow: 'rgba(13,148,136,0.28)' },
    { href: '/app/dishes', icon: ChefHat, title: 'home.dishes_title', desc: 'home.dishes_desc', from: '#0891b2', to: '#0e7490', shadow: 'rgba(8,145,178,0.28)' },
];

const moreCards = [
    { href: '/app/report/purchases', icon: FileBarChart2, title: 'home.reports_title', desc: 'home.reports_desc', color: '#059669', bg: '#ecfdf5' },
    { href: '/app/insights', icon: Lightbulb, title: 'home.insights_title', desc: 'home.insights_desc', color: '#d97706', bg: '#fffbeb' },
];

const steps = [
    { icon: ScanLine, text: 'home.step1' },
    { icon: ShieldCheck, text: 'home.step2' },
    { icon: Wallet, text: 'home.step3' },
];

const todayDate = new Date().toLocaleDateString('en-GB', { weekday: 'long', day: 'numeric', month: 'long' });
</script>

<template>
    <Head title="Home" />

    <div class="max-w-lg mx-auto px-4 pt-5 pb-10 space-y-6">

        <!-- Greeting -->
        <div class="rounded-3xl p-5" style="background: linear-gradient(135deg, #ecfdf5, #f0fdfa 60%, #ffffff); border: 1px solid #d1fae5;">
            <p class="text-xs font-semibold uppercase tracking-wider" style="color: #059669;">{{ todayDate }}</p>
            <h2 class="text-2xl font-bold text-slate-900 mt-1">{{ greeting }}, {{ firstName }}</h2>
            <p class="text-sm text-slate-500 mt-2 leading-relaxed">{{ $t('home.intro') }}</p>
        </div>

        <!-- Main areas -->
        <div class="space-y-3">
            <Link
                v-for="card in mainCards"
                :key="card.href"
                :href="card.href"
                class="group relative overflow-hidden rounded-3xl p-5 flex items-center gap-4 transition active:scale-[0.99]"
                :style="`background: linear-gradient(135deg, ${card.from}, ${card.to}); box-shadow: 0 8px 22px ${card.shadow};`"
            >
                <component :is="card.icon" class="absolute -right-4 -bottom-5 size-28 opacity-10 text-white" />
                <div class="size-14 rounded-2xl flex items-center justify-center shrink-0 backdrop-blur" style="background: rgba(255,255,255,0.2);">
                    <component :is="card.icon" style="width: 26px; height: 26px; color: white;" />
                </div>
                <div class="relative min-w-0 flex-1">
                    <p class="text-lg font-bold text-white">{{ $t(card.title) }}</p>
                    <p class="text-[13px] mt-0.5 leading-snug text-white/80">{{ $t(card.desc) }}</p>
                </div>
                <ArrowRight class="relative size-5 shrink-0 text-white/70 transition-transform group-hover:translate-x-0.5" />
            </Link>
        </div>

        <!-- Reports and insights -->
        <div class="grid grid-cols-2 gap-3">
            <Link
                v-for="card in moreCards"
                :key="card.href"
                :href="card.href"
                class="rounded-2xl bg-white p-4 transition active:scale-[0.99]"
                style="border: 1px solid #e2e8f0; box-shadow: 0 1px 3px rgba(15,23,42,0.05);"
            >
                <div class="size-10 rounded-xl flex items-center justify-center" :style="`background: ${card.bg};`">
                    <component :is="card.icon" class="size-5" :style="`color: ${card.color};`" />
                </div>
                <p class="font-bold text-slate-900 mt-3">{{ $t(card.title) }}</p>
                <p class="text-xs text-slate-500 mt-1 leading-snug">{{ $t(card.desc) }}</p>
            </Link>
        </div>

        <!-- How it works -->
        <div class="rounded-3xl bg-white p-5" style="border: 1px solid #e2e8f0;">
            <h3 class="text-sm font-bold text-slate-900">{{ $t('home.how_title') }}</h3>
            <ol class="mt-4 space-y-4">
                <li v-for="(step, i) in steps" :key="i" class="flex items-start gap-3">
                    <span class="size-9 rounded-xl flex items-center justify-center shrink-0" style="background: #ecfdf5;">
                        <component :is="step.icon" class="size-[18px]" style="color: #059669;" />
                    </span>
                    <p class="text-sm text-slate-600 leading-snug pt-1.5">
                        <span class="font-bold text-slate-900">{{ i + 1 }}.</span> {{ $t(step.text) }}
                    </p>
                </li>
            </ol>
        </div>
    </div>
</template>
