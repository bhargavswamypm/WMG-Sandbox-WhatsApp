public with sharing class TaskSendEmailController {

    // ─── Get Task Details ────────────────────────────────────────────────────
    @AuraEnabled(cacheable=true)
    public static Map<String, Object> getTaskDetails(String taskId) {
        List<Task> tasks = [
            SELECT Id, Subject, WhoId, Contact__c, OwnerId, Description
            FROM Task
            WHERE Id = :taskId
            LIMIT 1
        ];

        if (tasks.isEmpty()) return null;
        Task t = tasks[0];

        Map<String, Object> result = new Map<String, Object>();
        result.put('Id',          t.Id);
        result.put('Subject',     t.Subject);
        result.put('WhoId',       t.WhoId);
        result.put('Contact__c',  t.Contact__c);
        result.put('OwnerId',     t.OwnerId);
        result.put('Description', t.Description);
        return result;
    }

    // ─── Get Single Contact (WMG Team from Contact__c) ───────────────────────
    @AuraEnabled(cacheable=true)
    public static Map<String, Object> getContactDetails(String contactId) {
        if (String.isBlank(contactId)) return null;

        List<Contact> contacts = [
            SELECT Id, Name, Email, RecordType.Name
            FROM Contact
            WHERE Id = :contactId
            LIMIT 1
        ];

        if (contacts.isEmpty()) return null;

        Contact c = contacts[0];
        Map<String, Object> result = new Map<String, Object>();
        result.put('Id',             c.Id);
        result.put('Name',           c.Name);
        result.put('Email',          c.Email);
        result.put('RecordTypeName', c.RecordType != null ? c.RecordType.Name : '');
        return result;
    }

    @AuraEnabled
    public static List<Map<String, Object>> getWMGClientContacts(String taskId) {

        List<Map<String, Object>> result = new List<Map<String, Object>>();

        // Step 1: Get all relation IDs from TaskWhoRelation
        List<TaskWhoRelation> relations = [
            SELECT RelationId, Relation.Name
            FROM TaskWhoRelation
            WHERE TaskId = :taskId
        ];

        if (relations.isEmpty()) {
            // Fallback: just use WhoId directly
            List<Task> tasks = [SELECT WhoId FROM Task WHERE Id = :taskId LIMIT 1];
            if (!tasks.isEmpty() && tasks[0].WhoId != null) {
                String whoId = tasks[0].WhoId;
                String prefix = whoId.substring(0, 3);
                if (prefix == '003') {
                    List<Contact> cs = [SELECT Id, Name, Email, Account.IsPersonAccount, Account.Email__c FROM Contact WHERE Id = :whoId LIMIT 1];
                    if (!cs.isEmpty()) {
                        String email = '';
                        if (cs[0].Account != null && cs[0].Account.IsPersonAccount) {
                            email = cs[0].Account.Email__c != null ? cs[0].Account.Email__c : '';
                        } else {
                            email = cs[0].Email != null ? cs[0].Email : '';
                        }
                        result.add(new Map<String, Object>{ 'Id' => cs[0].Id, 'Name' => cs[0].Name, 'Email' => email });
                    }
                } else if (prefix == '001') {
                    List<Account> accts = [SELECT Id, Name, Email__c FROM Account WHERE Id = :whoId LIMIT 1];
                    if (!accts.isEmpty()) {
                        result.add(new Map<String, Object>{ 'Id' => accts[0].Id, 'Name' => accts[0].Name, 'Email' => accts[0].Email__c });
                    }
                }
            }
            return result;
        }

        // Step 2: Separate contacts vs person accounts by ID prefix
        Set<Id> contactIds = new Set<Id>();
        Set<Id> accountIds = new Set<Id>();
        Map<Id, String> nameFromRelation = new Map<Id, String>();

        for (TaskWhoRelation r : relations) {
            nameFromRelation.put(r.RelationId, r.Relation.Name);
            String prefix = String.valueOf(r.RelationId).substring(0, 3);
            if (prefix == '003') {
                contactIds.add(r.RelationId);
            } else {
                accountIds.add(r.RelationId);
            }
        }

        // Step 3: Fetch emails
        Map<Id, String> emailMap = new Map<Id, String>();

        // For Contacts and Person Accounts — all come as 003 Contact IDs in TaskWhoRelation
        // Person Accounts have IsPersonAccount = true on their linked Account
        if (!contactIds.isEmpty()) {
            for (Contact c : [
                SELECT Id, Name, Email, Account.IsPersonAccount, Account.Email__c
                FROM Contact
                WHERE Id IN :contactIds
            ]) {
                String email = '';
                if (c.Account != null && c.Account.IsPersonAccount) {
                    // Person Account — use Account's Email__c
                    email = c.Account.Email__c != null ? c.Account.Email__c : '';
                } else {
                    // Standard Contact — use standard Email
                    email = c.Email != null ? c.Email : '';
                }
                emailMap.put(c.Id, email);
            }
        }

        // accountIds will now be empty since all come as Contact IDs
        // but keep fallback just in case
        if (!accountIds.isEmpty()) {
            for (Account a : [SELECT Id, Email__c FROM Account WHERE Id IN :accountIds]) {
                emailMap.put(a.Id, a.Email__c != null ? a.Email__c : '');
            }
        }

        // Step 4: Build result in original order
        for (TaskWhoRelation r : relations) {
            result.add(new Map<String, Object>{
                'Id'    => r.RelationId,
                'Name'  => nameFromRelation.get(r.RelationId),
                'Email' => emailMap.containsKey(r.RelationId) ? emailMap.get(r.RelationId) : ''
            });
        }

        return result;
    }

    // ─── Get Org Wide Email Addresses ────────────────────────────────────────
    @AuraEnabled(cacheable=true)
    public static List<Map<String, String>> getOrgWideAddresses() {
        List<OrgWideEmailAddress> addresses = [
            SELECT Id, Address, DisplayName
            FROM OrgWideEmailAddress
            ORDER BY DisplayName
        ];

        List<Map<String, String>> result = new List<Map<String, String>>();
        for (OrgWideEmailAddress owa : addresses) {
            Map<String, String> addr = new Map<String, String>();
            addr.put('Id',          owa.Id);
            addr.put('Address',     owa.Address);
            addr.put('DisplayName', owa.DisplayName);
            result.add(addr);
        }
        return result;
    }

    // ─── Get Email Templates ─────────────────────────────────────────────────
    @AuraEnabled(cacheable=true)
    public static List<Map<String, String>> getEmailTemplates() {
        List<EmailTemplate> templates = [
            SELECT Id, Name, Subject, HtmlValue, Body
            FROM EmailTemplate
            WHERE IsActive = true
            ORDER BY Name
        ];

        List<Map<String, String>> result = new List<Map<String, String>>();
        for (EmailTemplate et : templates) {
            Map<String, String> t = new Map<String, String>();
            t.put('Id',       et.Id);
            t.put('Name',     et.Name);
            t.put('Subject',  et.Subject != null  ? et.Subject  : '');
            t.put('HtmlBody', et.HtmlValue != null ? et.HtmlValue : '');
            t.put('Body',     et.Body != null     ? et.Body     : '');
            result.add(t);
        }
        return result;
    }

    // ─── Render Template with dynamic merge field values ─────────────────────
    // Uses Messaging.renderStoredEmailTemplate to resolve {!Contact.Name} etc.
    @AuraEnabled
    public static Map<String, String> renderTemplate(String templateId, String taskId) {
        List<Task> tasks = [SELECT Id, WhoId, WhatId FROM Task WHERE Id = :taskId LIMIT 1];
        if (tasks.isEmpty()) return null;

        Task t = tasks[0];

        // whoId = Contact/Lead, whatId = related object (Account, Opportunity etc.)
        Messaging.SingleEmailMessage rendered = Messaging.renderStoredEmailTemplate(
            templateId,
            t.WhoId,    // recipient — resolves {!Contact.Name}, {!Contact.Email} etc.
            t.WhatId    // related object — resolves {!Account.Name} etc.
        );

        Map<String, String> result = new Map<String, String>();
        result.put('Subject',  rendered.getSubject()  != null ? rendered.getSubject()  : '');
        result.put('HtmlBody', rendered.getHtmlBody() != null ? rendered.getHtmlBody() : '');
        result.put('Body',     rendered.getPlainTextBody() != null ? rendered.getPlainTextBody() : '');
        return result;
    }

    // ─── MIME type helper ────────────────────────────────────────────────────
    private static String getMimeType(String fileExtension) {
        if (fileExtension == null) return 'application/octet-stream';
        Map<String, String> mimeMap = new Map<String, String>{
            'xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            'xls'  => 'application/vnd.ms-excel',
            'csv'  => 'text/csv',
            'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
            'doc'  => 'application/msword',
            'pptx' => 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
            'ppt'  => 'application/vnd.ms-powerpoint',
            'pdf'  => 'application/pdf',
            'png'  => 'image/png',
            'jpg'  => 'image/jpeg',
            'jpeg' => 'image/jpeg',
            'gif'  => 'image/gif',
            'txt'  => 'text/plain',
            'html' => 'text/html',
            'xml'  => 'application/xml',
            'json' => 'application/json',
            'zip'  => 'application/zip',
            'mp4'  => 'video/mp4',
            'mp3'  => 'audio/mpeg'
        };
        return mimeMap.containsKey(fileExtension.toLowerCase()) ? mimeMap.get(fileExtension.toLowerCase()) : 'application/octet-stream';
    }

    // ─── Send Task Email ─────────────────────────────────────────────────────
    @AuraEnabled
    public static void sendTaskEmail(
        List<String> toAddresses,
        List<String> ccAddresses,
        List<String> bccAddresses,
        String fromAddressId,
        String subject,
        String htmlBody,
        String plainBody,
        String taskId,
        String recipientType,
        List<Id> contentDocumentIds
    ) {
        List<Task> taskList = [SELECT Id, WhatId, WhoId FROM Task WHERE Id = :taskId LIMIT 1];
        if (taskList.isEmpty()) return;
        Task t = taskList[0];

        final Integer SIZE_LIMIT = 2097152; // 2MB

        List<Messaging.EmailFileAttachment> attachments   = new List<Messaging.EmailFileAttachment>();
        List<String[]> largeFilePairs                     = new List<String[]>();

        if (contentDocumentIds != null && !contentDocumentIds.isEmpty()) {
            for (ContentVersion cv : [
                SELECT Id, ContentDocumentId, VersionData,
                       Title, ContentSize, FileExtension
                FROM ContentVersion
                WHERE ContentDocumentId IN :contentDocumentIds
                AND IsLatest = true
            ]) {
                if (cv.ContentSize <= SIZE_LIMIT) {
                    // Small file — attach directly
                    Messaging.EmailFileAttachment f = new Messaging.EmailFileAttachment();
                    String ext      = cv.FileExtension != null ? cv.FileExtension.toLowerCase() : '';
                    String fileName = cv.Title;
                    if (!String.isBlank(ext) && !fileName.toLowerCase().endsWith('.' + ext)) {
                        fileName = fileName + '.' + ext;
                    }
                    f.setFileName(fileName);
                    f.setBody(cv.VersionData);
                    f.setContentType(getMimeType(ext));
                    attachments.add(f);

                } else {
                    // Large file — create ContentDistribution public link
                    ContentDistribution cd = new ContentDistribution();
                    cd.Name                             = cv.Title;
                    cd.ContentVersionId                 = cv.Id;
                    cd.PreferencesAllowViewInBrowser    = true;
                    cd.PreferencesLinkLatestVersion     = true;
                    cd.PreferencesAllowOriginalDownload = true;
                    cd.PreferencesPasswordRequired      = false;
                    cd.PreferencesNotifyOnVisit         = false;
                    insert cd;

                    ContentDistribution cdResult = [
                        SELECT DistributionPublicUrl, ContentDownloadUrl
                        FROM ContentDistribution
                        WHERE Id = :cd.Id
                        LIMIT 1
                    ];

                    String fileUrl = String.isNotBlank(cdResult.DistributionPublicUrl)
                        ? cdResult.DistributionPublicUrl
                        : cdResult.ContentDownloadUrl;

                    if (String.isNotBlank(fileUrl)) {
                        largeFilePairs.add(new String[]{ cv.Title, fileUrl });
                    }
                }
            }
        }

        // Build final HTML body — append large file download links
        String finalHtml = htmlBody != null ? htmlBody : '';
        if (!largeFilePairs.isEmpty()) {
            finalHtml +=
                '<br><br>' +
                '<table width="100%" cellpadding="0" cellspacing="0" border="0">' +
                '<tr><td style="padding:16px 0;border-top:2px solid #dddddd;">' +
                '<p style="margin:0 0 12px 0;font-family:Arial,sans-serif;font-size:15px;font-weight:bold;color:#000000;">Large File Downloads:</p>';

            for (String[] pair : largeFilePairs) {
                finalHtml +=
                    '<table cellpadding="0" cellspacing="0" border="0" style="margin-bottom:12px;">' +
                    '<tr><td style="padding:4px 0 2px 0;font-family:Arial,sans-serif;font-size:13px;color:#555555;">' + pair[0] + '</td></tr>' +
                    '<tr><td bgcolor="#1a73e8" style="border-radius:4px;padding:0;">' +
                    '<a href="' + pair[1] + '" target="_blank" style="display:block;padding:10px 24px;font-family:Arial,sans-serif;font-size:14px;font-weight:bold;color:#ffffff;text-decoration:none;">Click here to Download / View File</a>' +
                    '</td></tr></table>';
            }
            finalHtml += '</td></tr></table>';
        }

        String fullHtml =
            '<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.0 Transitional//EN" ' +
            '"http://www.w3.org/TR/xhtml1/DTD/xhtml1-transitional.dtd">' +
            '<html><head><meta http-equiv="Content-Type" content="text/html; charset=UTF-8"/></head>' +
            '<body style="margin:0;padding:16px;font-family:Arial,sans-serif;font-size:14px;color:#000000;">' +
            finalHtml + '</body></html>';

        // ── Send emails ──────────────────────────────────────────────────────────
        // IMPORTANT:
        //   1. targetObjectId is NEVER set — setting it causes EMAIL_ADDRESS_BOUNCED
        //      or INVALID_EMAIL_ADDRESS errors in production when the contact has a
        //      null/bounced email, even when we are sending to a different address.
        //   2. setSaveAsActivity(false) — must be false when targetObjectId is not set.
        //   3. Messaging.sendEmail(emails, false) — allOrNone=false means individual
        //      bad addresses are skipped silently instead of failing the whole batch.
        //   4. We validate each toAddr with a basic email regex before adding to list.

        List<Messaging.SingleEmailMessage> emails = new List<Messaging.SingleEmailMessage>();
        Pattern emailPattern = Pattern.compile('^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$');

        for (String toAddr : toAddresses) {
            if (String.isBlank(toAddr)) continue;

            // Skip addresses that are not valid email format
            Matcher m = emailPattern.matcher(toAddr.trim());
            if (!m.matches()) continue;

            Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();
            email.setToAddresses(new List<String>{ toAddr.trim() });
            email.setSubject(subject);
            email.setHtmlBody(fullHtml);
            email.setPlainTextBody(plainBody != null ? plainBody : '');

            if (ccAddresses  != null && !ccAddresses.isEmpty())  email.setCcAddresses(ccAddresses);
            if (bccAddresses != null && !bccAddresses.isEmpty()) email.setBccAddresses(bccAddresses);
            if (String.isNotBlank(fromAddressId)) email.setOrgWideEmailAddressId(fromAddressId);
            if (!attachments.isEmpty()) email.setFileAttachments(attachments);

            // NEVER set targetObjectId — avoids bounce/null-email errors in production
            // NEVER set setWhatId — avoids implicit targetObjectId requirement
            email.setSaveAsActivity(false);

            emails.add(email);
        }

        if (!emails.isEmpty()) {
            // allOrNone=false: bad addresses are skipped, not thrown as exceptions
            Messaging.sendEmail(emails, false);

            // Manually log a Task activity so sent email appears in Activity timeline.
            // We do NOT set WhoId here — setting WhoId can re-trigger bounce validation.
            Task logTask = new Task(
                Subject  = 'Email: ' + subject,
                Status   = 'Completed',
                Priority = 'Normal',
                Type     = 'Email',
                Description = plainBody != null ? plainBody.left(32000) : ''
            );
            if (t.WhatId != null) logTask.WhatId = t.WhatId;
            insert logTask;
        }
    }
}