public with sharing class SendBulkAccountEmailsQueueable implements Queueable {

    private List<Id> accountIds;
    private Id emailTemplateId;
    private String orgWideEmailAddressId; // EMAIL STRING from Flow
    private List<Id> attachmentDocumentIds;

    public SendBulkAccountEmailsQueueable(
        List<Id> accountIds,
        Id emailTemplateId,
        List<Id> attachmentDocumentIds,
        String orgWideEmailAddressId
    ) {
        this.accountIds = accountIds;
        this.emailTemplateId = emailTemplateId;
        this.attachmentDocumentIds = attachmentDocumentIds;
        this.orgWideEmailAddressId = orgWideEmailAddressId;
    }

    public void execute(QueueableContext context) {

        // ✅ Convert EMAIL STRING → OrgWideEmailAddress Id
        Id orgWideEmailId = getOrgWideEmailId(orgWideEmailAddressId);

        List<Messaging.SingleEmailMessage> emailBatch = new List<Messaging.SingleEmailMessage>();

        EmailTemplate template = [
            SELECT Id, Subject, HtmlValue, Body
            FROM EmailTemplate
            WHERE Id = :emailTemplateId
            LIMIT 1
        ];

        Set<String> fieldsToQuery = extractMergeFields(template);
        fieldsToQuery.addAll(new Set<String>{
            'Id','Email__c','IsPersonAccount','PersonContactId'
        });

        String soqlQuery =
            'SELECT ' + String.join(new List<String>(fieldsToQuery), ', ') +
            ' FROM Account WHERE Id IN :accountIds AND Email__c != NULL';

        List<Account> accounts = Database.query(soqlQuery);

        for (Account acc : accounts) {

            Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();
            email.setToAddresses(new String[]{ acc.Email__c });

            // ✅ APPLY FROM ADDRESS
            if (orgWideEmailId != null) {
                email.setOrgWideEmailAddressId(orgWideEmailId);
            }

            if (acc.IsPersonAccount && acc.PersonContactId != null) {
                email.setTemplateId(emailTemplateId);
                email.setTargetObjectId(acc.PersonContactId);
                email.setWhatId(acc.Id);
            } else {
                email.setSubject(renderTemplate(template.Subject, acc));
                email.setHtmlBody(renderTemplate(
                    template.HtmlValue != null ? template.HtmlValue : template.Body,
                    acc
                ));
                email.setWhatId(acc.Id);
            }

            email.setSaveAsActivity(true);

            if (attachmentDocumentIds != null && !attachmentDocumentIds.isEmpty()) {
                email.setEntityAttachments(attachmentDocumentIds);
            }

            emailBatch.add(email);

            if (emailBatch.size() == 100) {
                Messaging.sendEmail(emailBatch);
                emailBatch.clear();
            }
        }

        if (!emailBatch.isEmpty()) {
            Messaging.sendEmail(emailBatch);
        }
    }

    // 🔹 Convert Email String → OrgWideEmailAddress.Id
    private static Id getOrgWideEmailId(String emailAddress) {
        if (String.isBlank(emailAddress)) return null;

        List<OrgWideEmailAddress> owea = [
            SELECT Id
            FROM OrgWideEmailAddress
            WHERE Address = :emailAddress
            LIMIT 1
        ];

        return owea.isEmpty() ? null : owea[0].Id;
    }

    /* ---------- helper methods (unchanged logic) ---------- */

    private Set<String> extractMergeFields(EmailTemplate template) {
        Set<String> fields = new Set<String>();
        String content =
            (template.Subject ?? '') +
            (template.HtmlValue ?? '') +
            (template.Body ?? '');

        Matcher m = Pattern.compile('\\{!Account\\.([a-zA-Z0-9_.]+)\\}')
            .matcher(content);

        while (m.find()) fields.add(m.group(1));
        return fields;
    }

    private String renderTemplate(String template, Account acc) {
        if (String.isBlank(template)) return template;

        Matcher m = Pattern.compile('\\{!Account\\.([a-zA-Z0-9_.]+)\\}')
            .matcher(template);

        String result = template;
        while (m.find()) {
            Object val = getFieldValue(acc, m.group(1));
            result = result.replace(m.group(0), val == null ? '' : String.valueOf(val));
        }
        return result;
    }

    private Object getFieldValue(SObject record, String path) {
        List<String> parts = path.split('\\.');
        SObject curr = record;
        for (Integer i = 0; i < parts.size() - 1; i++) {
            curr = curr.getSObject(parts[i]);
            if (curr == null) return null;
        }
        return curr.get(parts[parts.size() - 1]);
    }
}