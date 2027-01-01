import assert from "node:assert/strict";
import { test } from "node:test";
import { channelOf, usualRoute } from "../src/page/host/notifications/channels.ts";
import { draftOfTarget, firstRule, formOf, freeName, isRuleReady, isTargetFilled, metricDraft, metricsOf, newTarget, openedByHand, recipeIn, ruleTelling, secretsOf, targetOf, usualPort, withForm, withRecipe, writtenFrom } from "../src/page/host/notifications/drafts.ts";
import { sentenceFor } from "../src/page/host/notifications/words.ts";
import { audienceOf, newRule, type Plan, readHours, type Rule, ruleOptions, type Target, writeHours } from "../src/page/proxmox/notifications.ts";
import { optionsBetween, optionsFrom } from "../src/page/proxmox/options.ts";
import { failedBackup, filled, fillTemplate, newWebhook, readWebhook, recipeOf, secretIn, TemplateFlaw, webhookFrom, webhookOptions } from "../src/page/proxmox/webhook.ts";

const phone: Target = { id: "telephone", comment: "Téléphone", isOn: true, route: usualRoute("ntfy"), origin: "user-created" }, mail: Target = { id: "mail-to-root", comment: "Send mails to root@pam's email address", isOn: true, route: usualRoute("mail"), origin: "builtin" };
const plan = (rules: Partial<Rule>[] = []): Plan => ({ targets: [phone, mail], rules: rules.map(rule => newRule({ targets: ["telephone"], ...rule })), kinds: ["sendmail", "smtp", "gotify", "webhook"], values: [{ field: "job-id", value: "backup-1", comment: "La nuit" }] });

test("a rule is said in a sentence", () => {
  const say = (rule: Partial<Rule>) => sentenceFor(plan(), newRule({ targets: ["telephone"], ...rule })), type = (...values: string[]) => ({ is: "among" as const, field: "type", values });
  assert.equal(say({}), "Tout va à Téléphone");
  assert.equal(say({ targets: [] }), "Tout ne va nulle part");
  assert.equal(say({ conditions: [type("vzdump"), { is: "severity", severities: ["error"] }], targets: ["telephone", "mail-to-root"] }), "Les sauvegardes qui échouent vont à Téléphone et Mail de root");
  assert.equal(say({ conditions: [{ is: "severity", severities: ["warning", "error"] }] }), "Ce qui pose problème va à Téléphone");
  assert.equal(say({ conditions: [type("vzdump", "package-updates"), { is: "among", field: "hostname", values: ["aris"] }], isInverted: true }), "Tout sauf les sauvegardes et les mises à jour sur aris va à Téléphone");
  assert.equal(say({ conditions: [{ is: "hours", text: "mon..fri 8:00-18:00" }] }), "Tout du lundi au vendredi de 08:00 à 18:00 va à Téléphone");
  assert.equal(say({ conditions: [type("vzdump"), { is: "among", field: "job-id", values: ["backup-1"] }] }), "Les sauvegardes de «\u00A0La nuit\u00A0» vont à Téléphone");
  assert.deepEqual(readHours("sat,sun 9:30-17"), { days: [6, 7], start: 570, end: 1020 });
  assert.equal(readHours("20:00-8:00"), undefined);
  assert.equal(writeHours({ days: [1, 2, 3], start: 480, end: 1080 }), "mon..wed 08:00-18:00");
});

test("who hears of what is known, hour by hour and job by job", () => {
  const heard = (rule: Partial<Rule>, event: Parameters<typeof audienceOf>[1] = "failedBackup") => audienceOf(plan([rule]), event, ["aris"]);
  assert.equal(heard({}), "always");
  assert.equal(heard({ isOn: false }), "nobody");
  assert.equal(heard({ conditions: [{ is: "severity", severities: ["error"] }] }, "doneBackup"), "nobody");
  assert.equal(heard({ conditions: [{ is: "hours", text: "8-18" }] }), "sometimes");
  assert.equal(heard({ conditions: [{ is: "hours", text: "0:00-23:59" }] }), "always");
  assert.equal(heard({ conditions: [{ is: "pattern", field: "job-id", pattern: "^backup" }] }), "sometimes");
  assert.equal(heard({ conditions: [{ is: "severity", severities: ["info"] }], isInverted: true }), "always");
  assert.equal(audienceOf({ ...plan([{}]), targets: [{ ...phone, isOn: false }] }, "updates", ["aris"]), "nobody");
});

test("a template is written the way Proxmox does, and what it cannot be is said", () => {
  const values = { title: 'Un "titre"', message: "a\nb", severity: "error", fields: { type: "vzdump" }, secrets: { token: "x" } }, flaw = (text: string) => { try { fillTemplate(text, values); return undefined; } catch (error) { return error instanceof TemplateFlaw ? [error.is, error.about] : error; } };
  assert.equal(fillTemplate('{"t": "{{ escape title }}", "m": {{ json message }}}', values), '{"t": "Un \\"titre\\"", "m": "a\\nb"}');
  assert.equal(fillTemplate('{{#if (eq severity "error")}}haut{{else}}bas{{/if}}{{#unless fields.job-id}} !{{/unless}}', values), "haut !");
  assert.equal(fillTemplate("{{{ url-encode title }}}{{!-- rien --}}\\{{ title }}", values), "Un%20%22titre%22{{ title }}");
  assert.deepEqual([flaw("{{ title"), flaw("{{#if title}}a"), flaw("{{ mesage }}"), flaw("{{ shout title }}"), flaw("{{#each fields}}{{/each}}"), flaw("{{ secrets.chat }}")?.toString()], [["unclosed", "{{ title"], ["unclosed", "{{#if"], ["unknownValue", "mesage"], ["unknownHelper", "shout"], ["elaborate", "#each fields"], "unknownValue,secrets.chat"]);
});

test("the ready-made webhooks are recognised when they come back, and hide their secrets", () => {
  for (const hasDetails of [true, false]) for (const recipe of [{ service: "ntfy" as const, server: "https://ntfy.sh", hasToken: true, hasDetails }, { service: "ntfy" as const, server: "https://a.example", hasToken: false, hasDetails }, ...(["discord", "slack", "telegram"] as const).map(service => ({ service, hasDetails }))]) {
    const webhook = webhookFrom(recipe), back = readWebhook(optionsFrom(webhookOptions(webhook, { token: "secret", topic: "sujet", chat: "1" })));
    assert.deepEqual(recipeOf(back), recipe);
    assert.doesNotThrow(() => filled(webhook, failedBackup("web", "aris")));
  }
  assert.equal(recipeOf(newWebhook({ address: "https://example.org" })), undefined);
  assert.equal(secretIn("discord", " https://discord.com/api/webhooks/123/aB-c_d "), "123/aB-c_d");
  assert.equal(filled(webhookFrom({ service: "slack", hasDetails: false }), failedBackup("web", "aris")).address, "https://hooks.slack.com/services/••••••");
});

test("only what differs is sent, and a secret that was not typed stays", () => {
  const old = optionsFrom({ comment: "A", port: 25, target: ["a", "b"], disable: "1" });
  assert.deepEqual(optionsBetween(old, optionsFrom({ comment: "B", port: 25, target: ["a"] }), { password: "" }), { comment: "B", target: "a", delete: ["disable"] });
  assert.deepEqual(optionsBetween(old, old, { password: "x" }), { password: "x" });
  assert.deepEqual(optionsBetween(old, {}, {}, true), { delete: "comment,disable,port,target" });
  assert.deepEqual(ruleOptions(newRule({ targets: ["a"], conditions: [{ is: "among", field: "type", values: ["vzdump", "fencing"] }, { is: "severity", severities: ["error", "info"] }] })), { mode: ["all"], target: ["a"], "match-severity": ["info,error"], "match-field": ["exact:type=vzdump,fencing"] });
});

test("a destination only needs what its service gives", () => {
  const draft = newTarget("ntfy"), target = targetOf(draft, plan());
  assert.match(secretsOf(draft).topic!, /^proxmox-[a-z2-9]{10}$/);
  assert.deepEqual([isTargetFilled(draft), target.id, target.comment], [true, "telephone-2", "Téléphone"]);
  assert.equal(sentenceFor(plan(), firstRule(draft, phone, plan())!), "Les sauvegardes qui échouent vont à Téléphone");
  assert.equal(firstRule({ ...draft, start: "everything" }, phone, plan())!.id, "regle-telephone");
  assert.equal(freeName(plan(), "Téléphone de Paul"), "telephone-de-paul");
  const discord = withForm({ ...draft, channel: "discord" }, { typed: { token: "https://discord.com/api/webhooks/12/ab" } });
  assert.deepEqual([isTargetFilled(discord), secretsOf(discord).token, channelOf(targetOf(discord, plan()).route)], [true, "12/ab", "discord"]);
  const hand = openedByHand(discord);
  assert.deepEqual([recipeIn(hand), secretsOf(hand).token, isTargetFilled(hand)], [undefined, "12/ab", true]);
  const gmail = writtenFrom({ ...draft, channel: "smtp" }, "moi@gmail.com"), form = formOf(gmail);
  assert.deepEqual(form.route.is === "smtp" && [form.route.smtp.server, form.route.smtp.user, form.recipients, isTargetFilled(gmail)], ["smtp.gmail.com", "moi@gmail.com", "moi@gmail.com", false]);
  assert.equal(isTargetFilled(draftOfTarget(phone)), false);
  const recipe = recipeIn(draftOfTarget(phone))!;
  assert.equal(isTargetFilled(withRecipe(draftOfTarget(phone), { ...recipe, hasDetails: false })), true);
  assert.equal(isRuleReady(ruleTelling(["failedBackup"], plan())), true);
  assert.deepEqual([usualPort(metricDraft()), metricsOf({ ...metricDraft(), name: "maison", server: "influx.lan" }).port], [8086, 8086]);
});
