public with sharing class SendEmailController {

    /* ─────────────────────────────────────────
       INNER CLASS — OrgWideEmailWrapper
    ───────────────────────────────────────── */
    public class OrgWideEmailWrapper {
        @AuraEnabled public Id     id;
        @AuraEnabled public String address;
        @AuraEnabled public String displayName;

        public OrgWideEmailWrapper(Id id, String address, String displayName) {
            this.id          = id;
            this.address     = address;
            this.displayName = displayName;
        }
    }

    /* ─────────────────────────────────────────
       EMAIL TEMPLATES
    ───────────────────────────────────────── */
    @AuraEnabled(cacheable=true)
    public static List<EmailTemplate> getEmailTemplates() {
        return [
            SELECT Id, Name, Subject, HtmlValue, Body
            FROM EmailTemplate
            WHERE IsActive = true
        ];
    }

    @AuraEnabled(cacheable=true)
    public static EmailTemplate getTemplateById(Id templateId) {
        return [
            SELECT Id, Subject, HtmlValue, Body
            FROM EmailTemplate
            WHERE Id = :templateId
            LIMIT 1
        ];
    }

    /* ─────────────────────────────────────────
       FROM ADDRESSES
    ───────────────────────────────────────── */
    @AuraEnabled(cacheable=true)
    public static List<OrgWideEmailWrapper> getFromAddresses() {
        List<OrgWideEmailWrapper> result = new List<OrgWideEmailWrapper>();
        for (OrgWideEmailAddress owea : [
            SELECT Id, Address, DisplayName
            FROM OrgWideEmailAddress
            WHERE IsAllowAllProfiles = true
        ]) {
            result.add(new OrgWideEmailWrapper(owea.Id, owea.Address, owea.DisplayName));
        }
        return result;
    }

    /* ─────────────────────────────────────────
       GET TO EMAIL
    ───────────────────────────────────────── */
    @AuraEnabled(cacheable=true)
    public static String getToEmail(Id opportunityId) {
        Opportunity opp = [
            SELECT Account.Email__c
            FROM Opportunity
            WHERE Id = :opportunityId
            LIMIT 1
        ];
        return opp.Account.Email__c;
    }

    /* ─────────────────────────────────────────
       HELPER: file extension → MIME type
    ───────────────────────────────────────── */
    private static String getMimeType(String fileExtension) {
        if (fileExtension == null) return 'application/octet-stream';

        Map<String, String> mimeMap = new Map<String, String>{
            'xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            'xls'  => 'application/vnd.ms-excel',
            'xlsm' => 'application/vnd.ms-excel.sheet.macroEnabled.12',
            'xlsb' => 'application/vnd.ms-excel.sheet.binary.macroEnabled.12',
            'xltx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.template',
            'xltm' => 'application/vnd.ms-excel.template.macroEnabled.12',
            'csv'  => 'text/csv',
            'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
            'doc'  => 'application/msword',
            'dotx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.template',
            'pptx' => 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
            'ppt'  => 'application/vnd.ms-powerpoint',
            'pdf'  => 'application/pdf',
            'png'  => 'image/png',
            'jpg'  => 'image/jpeg',
            'jpeg' => 'image/jpeg',
            'gif'  => 'image/gif',
            'bmp'  => 'image/bmp',
            'svg'  => 'image/svg+xml',
            'webp' => 'image/webp',
            'txt'  => 'text/plain',
            'html' => 'text/html',
            'htm'  => 'text/html',
            'xml'  => 'application/xml',
            'json' => 'application/json',
            'zip'  => 'application/zip',
            'rar'  => 'application/x-rar-compressed',
            '7z'   => 'application/x-7z-compressed',
            'mp4'  => 'video/mp4',
            'mp3'  => 'audio/mpeg',
            'mov'  => 'video/quicktime',
            'avi'  => 'video/x-msvideo'
        };

        String ext = fileExtension.toLowerCase().trim();
        return mimeMap.containsKey(ext) ? mimeMap.get(ext) : 'application/octet-stream';
    }

    /* ─────────────────────────────────────────
       SEND EMAIL (EXACT SAME AS CASE - with merge fields)
    ───────────────────────────────────────── */
    @AuraEnabled
    public static void sendEmail(
        Id opportunityId,
        Id templateId,
        String toAddress,
        String ccAddress,
        String bccAddress,
        String subject,
        String body,
        Id orgWideEmailId,
        List<Id> contentDocumentIds
    ) {
        if (String.isBlank(toAddress)) {
            throw new AuraHandledException('Recipient (To) address is required.');
        }

        // Query Opportunity with all related fields
        Opportunity opp = [
            SELECT
                Id, Name, StageName, Amount, CloseDate, Type,
                Description, NextStep, Probability,
                Account.Name, Account.BillingStreet, Account.BillingCity,
                Account.BillingState, Account.BillingPostalCode, Account.BillingCountry,
                Owner.Name, Owner.Email
            FROM Opportunity
            WHERE Id = :opportunityId
            LIMIT 1
        ];

        /* ---------- MERGE FIELDS ---------- */
        String finalSubject = subject;
        String finalBody    = body;

        if (!String.isBlank(finalSubject) || !String.isBlank(finalBody)) {
            Map<String, String> mergeMap = new Map<String, String>{
                '{{{Opportunity.Name}}}'            => String.valueOf(opp.Name),
                '{{{Opportunity.StageName}}}'       => String.valueOf(opp.StageName),
                '{{{Opportunity.Amount}}}'          => String.valueOf(opp.Amount),
                '{{{Opportunity.CloseDate}}}'       => String.valueOf(opp.CloseDate),
                '{{{Opportunity.Type}}}'            => String.valueOf(opp.Type),
                '{{{Opportunity.Description}}}'     => String.valueOf(opp.Description),
                '{{{Opportunity.NextStep}}}'        => String.valueOf(opp.NextStep),
                '{{{Opportunity.Probability}}}'     => String.valueOf(opp.Probability),
                '{{{Opportunity.Account.Name}}}'    => opp.Account != null ? opp.Account.Name : '',
                '{{{Opportunity.Owner.Name}}}'      => opp.Owner != null ? opp.Owner.Name : '',
                '{{{Opportunity.Owner.Email}}}'     => opp.Owner != null ? opp.Owner.Email : '',
                '{{{Account.Name}}}'                => opp.Account != null ? opp.Account.Name : '',
                '{{{Account.BillingStreet}}}'       => opp.Account != null ? String.valueOf(opp.Account.BillingStreet) : '',
                '{{{Account.BillingCity}}}'         => opp.Account != null ? String.valueOf(opp.Account.BillingCity) : '',
                '{{{Account.BillingState}}}'        => opp.Account != null ? String.valueOf(opp.Account.BillingState) : '',
                '{{{Account.BillingPostalCode}}}'   => opp.Account != null ? String.valueOf(opp.Account.BillingPostalCode) : '',
                '{{{Account.BillingCountry}}}'      => opp.Account != null ? String.valueOf(opp.Account.BillingCountry) : ''
            };

            for (String key : mergeMap.keySet()) {
                String val = mergeMap.get(key);
                if (val == null) val = '';
                if (finalSubject != null) finalSubject = finalSubject.replace(key, val);
                if (finalBody != null)    finalBody    = finalBody.replace(key, val);
            }
        }

        /* ---------- PROCESS ATTACHMENTS (1 MB threshold) ---------- */
        final Integer ONE_MB = 1048576;

        List<Messaging.EmailFileAttachment> attachments = new List<Messaging.EmailFileAttachment>();
        List<String[]> largeFilePairs = new List<String[]>();

        if (contentDocumentIds != null && !contentDocumentIds.isEmpty()) {
            for (ContentVersion cv : [
                SELECT Id, ContentDocumentId, VersionData,
                       Title, ContentSize, FileExtension, FileType
                FROM ContentVersion
                WHERE ContentDocumentId IN :contentDocumentIds
                AND IsLatest = true
            ]) {
                if (cv.ContentSize <= ONE_MB) {
                    Messaging.EmailFileAttachment f = new Messaging.EmailFileAttachment();

                    String fileName = cv.Title;
                    String ext = cv.FileExtension != null ? cv.FileExtension.toLowerCase() : '';

                    if (!String.isBlank(ext) && !fileName.toLowerCase().endsWith('.' + ext)) {
                        fileName = fileName + '.' + ext;
                    }

                    f.setFileName(fileName);
                    f.setBody(cv.VersionData);
                    f.setContentType(getMimeType(ext));
                    attachments.add(f);

                } else {
                    // Large file — create public link
                    ContentDistribution cd = new ContentDistribution();
                    cd.Name                             = cv.Title;
                    cd.ContentVersionId                 = cv.Id;
                    cd.PreferencesAllowViewInBrowser    = true;
                    cd.PreferencesLinkLatestVersion     = true;
                    cd.PreferencesAllowOriginalDownload = true;
                    cd.PreferencesPasswordRequired      = false;
                    cd.PreferencesNotifyOnVisit         = false;
                    insert cd;

                    ContentDistribution cdQueried = [
                        SELECT DistributionPublicUrl, ContentDownloadUrl
                        FROM ContentDistribution
                        WHERE Id = :cd.Id
                        LIMIT 1
                    ];

                    String fileUrl = !String.isBlank(cdQueried.DistributionPublicUrl)
                        ? cdQueried.DistributionPublicUrl
                        : cdQueried.ContentDownloadUrl;

                    if (!String.isBlank(fileUrl)) {
                        largeFilePairs.add(new String[]{ cv.Title, fileUrl });
                    }
                }
            }
        }

        /* ---------- BUILD EMAIL BODY ---------- */
        String emailContent = (finalBody != null) ? finalBody : '';

        if (!largeFilePairs.isEmpty()) {
            emailContent +=
                '<br><br>' +
                '<table width="100%" cellpadding="0" cellspacing="0" border="0">' +
                '<tr><td style="padding:16px 0;border-top:2px solid #dddddd;">' +
                '<p style="margin:0 0 12px 0;font-family:Arial,sans-serif;' +
                'font-size:15px;font-weight:bold;color:#000000;">Large File Downloads:</p>';

            for (String[] pair : largeFilePairs) {
                emailContent +=
                    '<table cellpadding="0" cellspacing="0" border="0" style="margin-bottom:12px;">' +
                    '<tr><td style="padding:4px 0 2px 0;font-family:Arial,sans-serif;' +
                    'font-size:13px;color:#555555;">' + pair[0] + '</td></tr>' +
                    '<tr><td bgcolor="#1a73e8" style="border-radius:4px;padding:0;">' +
                    '<a href="' + pair[1] + '" target="_blank" ' +
                    'style="display:block;padding:10px 24px;font-family:Arial,sans-serif;' +
                    'font-size:14px;font-weight:bold;color:#ffffff;text-decoration:none;' +
                    'cursor:pointer;pointer-events:auto;">Click here to Download / View File' +
                    '</a></td></tr></table>';
            }

            emailContent += '</td></tr></table>';
        }

        String fullHtml =
            '<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.0 Transitional//EN" ' +
            '"http://www.w3.org/TR/xhtml1/DTD/xhtml1-transitional.dtd">' +
            '<html xmlns="http://www.w3.org/1999/xhtml"><head>' +
            '<meta http-equiv="Content-Type" content="text/html; charset=UTF-8"/>' +
            '<meta name="viewport" content="width=device-width,initial-scale=1.0"/>' +
            '</head><body style="margin:0;padding:16px;font-family:Arial,sans-serif;' +
            'font-size:14px;color:#000000;background-color:#ffffff;">' +
            emailContent +
            '</body></html>';

        /* ---------- SEND EMAIL ---------- */
        Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
        mail.setSubject(finalSubject);
        mail.setHtmlBody(fullHtml);
        mail.setToAddresses(new List<String>{ toAddress });

        if (!String.isBlank(ccAddress))  mail.setCcAddresses(ccAddress.split(';'));
        if (!String.isBlank(bccAddress)) mail.setBccAddresses(bccAddress.split(';'));
        if (orgWideEmailId != null)      mail.setOrgWideEmailAddressId(orgWideEmailId);
        if (!attachments.isEmpty())      mail.setFileAttachments(attachments);

        mail.setSaveAsActivity(false);
        Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ mail });

        /* ---------- LOG TASK ON OPPORTUNITY ---------- */
        String logBody = 'Email sent to: ' + toAddress + '\nSubject: ' + finalSubject;
        if (!largeFilePairs.isEmpty()) {
            logBody += '\n\nLarge File Download Links:';
            for (String[] pair : largeFilePairs) {
                logBody += '\n' + pair[0] + ': ' + pair[1];
            }
        }

        Task t         = new Task();
        t.WhatId       = opportunityId;
        t.Subject      = 'Email Sent: ' + finalSubject;
        t.Description  = logBody;
        t.Status       = 'Completed';
        t.ActivityDate = Date.today();
        t.Type         = 'Email';
        insert t;
    }
}