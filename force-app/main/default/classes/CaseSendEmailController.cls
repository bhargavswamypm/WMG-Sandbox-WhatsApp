public with sharing class CaseSendEmailController {

    /* ---------- CASE DETAILS ---------- */
    @AuraEnabled(cacheable=true)
    public static Map<String, String> getCaseEmailDetails(Id caseId) {
        Case c = [
            SELECT Status, Account.Email__c
            FROM Case
            WHERE Id = :caseId
        ];
        return new Map<String, String>{
            'status' => c.Status,
            'email'  => c.Account.Email__c
        };
    }

    /* ---------- EMAIL TEMPLATES ---------- */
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
            SELECT Subject, HtmlValue, Body
            FROM EmailTemplate
            WHERE Id = :templateId
        ];
    }

    /* ---------- FROM ADDRESSES ---------- */
    @AuraEnabled(cacheable=true)
    public static List<OrgWideEmailWrapper> getFromAddresses() {
        List<OrgWideEmailWrapper> res = new List<OrgWideEmailWrapper>();
        for (OrgWideEmailAddress o : [
            SELECT Id, Address, DisplayName
            FROM OrgWideEmailAddress
        ]) {
            res.add(new OrgWideEmailWrapper(o.Id, o.Address, o.DisplayName));
        }
        return res;
    }

    /* -----------------------------------------------
       HELPER: map file extension → correct MIME type
       ----------------------------------------------- */
    private static String getMimeType(String fileExtension) {
        if (fileExtension == null) return 'application/octet-stream';

        Map<String, String> mimeMap = new Map<String, String>{
            // Excel
            'xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            'xls'  => 'application/vnd.ms-excel',
            'xlsm' => 'application/vnd.ms-excel.sheet.macroEnabled.12',
            'xlsb' => 'application/vnd.ms-excel.sheet.binary.macroEnabled.12',
            'xltx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.template',
            'xltm' => 'application/vnd.ms-excel.template.macroEnabled.12',
            'csv'  => 'text/csv',

            // Word
            'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
            'doc'  => 'application/msword',
            'dotx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.template',

            // PowerPoint
            'pptx' => 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
            'ppt'  => 'application/vnd.ms-powerpoint',

            // PDF
            'pdf'  => 'application/pdf',

            // Images
            'png'  => 'image/png',
            'jpg'  => 'image/jpeg',
            'jpeg' => 'image/jpeg',
            'gif'  => 'image/gif',
            'bmp'  => 'image/bmp',
            'svg'  => 'image/svg+xml',
            'webp' => 'image/webp',

            // Text
            'txt'  => 'text/plain',
            'html' => 'text/html',
            'htm'  => 'text/html',
            'xml'  => 'application/xml',
            'json' => 'application/json',

            // Archives
            'zip'  => 'application/zip',
            'rar'  => 'application/x-rar-compressed',
            '7z'   => 'application/x-7z-compressed',

            // Audio / Video
            'mp4'  => 'video/mp4',
            'mp3'  => 'audio/mpeg',
            'mov'  => 'video/quicktime',
            'avi'  => 'video/x-msvideo'
        };

        String ext = fileExtension.toLowerCase().trim();
        return mimeMap.containsKey(ext)
            ? mimeMap.get(ext)
            : 'application/octet-stream';
    }

    /* ---------- SEND EMAIL ---------- */
    @AuraEnabled
    public static void sendEmail(
        Id caseId,
        Id templateId,
        String toAddress,
        String ccAddress,
        String bccAddress,
        String subject,
        String body,
        Id orgWideEmailId,
        List<Id> contentDocumentIds
    ) {
        Case c = [
            SELECT
                Id, CaseNumber, Status, Subject, Type, Priority,
                Origin, Reason, Description, SuppliedCompany,
                SuppliedEmail, SuppliedPhone, ContactId, AccountId,
                Account.IsPersonAccount, Account.PersonContactId
            FROM Case
            WHERE Id = :caseId
        ];

        Id targetContactId;
        if (c.ContactId != null) {
            targetContactId = c.ContactId;
        } else if (
            c.AccountId != null &&
            c.Account.IsPersonAccount &&
            c.Account.PersonContactId != null
        ) {
            targetContactId = c.Account.PersonContactId;
        } else if (!String.isBlank(c.SuppliedEmail)) {
            Contact newCon = new Contact(
                LastName = 'Case Contact',
                Email    = c.SuppliedEmail
            );
            insert newCon;
            c.ContactId = newCon.Id;
            update c;
            targetContactId = newCon.Id;
        }

        if (templateId != null && targetContactId == null) {
            throw new AuraHandledException(
                'Case must have a Contact to use Lightning Email Templates.'
            );
        }

        /* ---------- MERGE FIELDS ---------- */
        String finalBody = body;
        if (!String.isBlank(finalBody)) {
            Map<String, String> mergeMap = new Map<String, String>{
                '{{{Case.CaseNumber}}}'      => String.valueOf(c.CaseNumber),
                '{{{Case.Status}}}'          => String.valueOf(c.Status),
                '{{{Case.Subject}}}'         => String.valueOf(c.Subject),
                '{{{Case.Type}}}'            => String.valueOf(c.Type),
                '{{{Case.Priority}}}'        => String.valueOf(c.Priority),
                '{{{Case.SuppliedCompany}}}' => String.valueOf(c.SuppliedCompany),
                '{{{Case.SuppliedEmail}}}'   => String.valueOf(c.SuppliedEmail),
                '{{{Case.SuppliedPhone}}}'   => String.valueOf(c.SuppliedPhone),
                '{{{Case.Origin}}}'          => String.valueOf(c.Origin),
                '{{{Case.Reason}}}'          => String.valueOf(c.Reason),
                '{{{Case.Description}}}'     => String.valueOf(c.Description)
            };
            for (String key : mergeMap.keySet()) {
                String val = mergeMap.get(key);
                if (val == null) val = '';
                finalBody = finalBody.replace(key, val);
            }
        }

        /* ---------- PROCESS ATTACHMENTS (1 MB threshold) ---------- */
        final Integer ONE_MB = 1048576;

        List<Messaging.EmailFileAttachment> attachments =
            new List<Messaging.EmailFileAttachment>();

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
                    Messaging.EmailFileAttachment f =
                        new Messaging.EmailFileAttachment();

                    // ✅ Set correct file name WITH extension
                    String fileName = cv.Title;
                    String ext      = cv.FileExtension != null
                                        ? cv.FileExtension.toLowerCase()
                                        : '';

                    // Ensure file name has extension
                    if (!String.isBlank(ext) && !fileName.toLowerCase().endsWith('.' + ext)) {
                        fileName = fileName + '.' + ext;
                    }

                    // ✅ Set correct MIME type — fixes Excel/Word/etc not opening
                    String mimeType = getMimeType(ext);

                    f.setFileName(fileName);
                    f.setBody(cv.VersionData);
                    f.setContentType(mimeType); // ✅ THIS is what fixes Excel not opening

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
                'font-size:15px;font-weight:bold;color:#000000;">' +
                'Large File Downloads:</p>';

            for (String[] pair : largeFilePairs) {
                String title   = pair[0];
                String fileUrl = pair[1];
                emailContent +=
                    '<table cellpadding="0" cellspacing="0" border="0" ' +
                    'style="margin-bottom:12px;">' +
                    '<tr><td style="padding:4px 0 2px 0;font-family:Arial,sans-serif;' +
                    'font-size:13px;color:#555555;">' + title + '</td></tr>' +
                    '<tr><td bgcolor="#1a73e8" style="border-radius:4px;padding:0;">' +
                    '<a href="' + fileUrl + '" target="_blank" ' +
                    'style="display:block;padding:10px 24px;' +
                    'font-family:Arial,sans-serif;font-size:14px;font-weight:bold;' +
                    'color:#ffffff;text-decoration:none;cursor:pointer;' +
                    'pointer-events:auto;">' +
                    'Click here to Download / View File' +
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
        mail.setSubject(subject);
        mail.setHtmlBody(fullHtml);
        mail.setToAddresses(new List<String>{ toAddress });

        if (!String.isBlank(ccAddress))
            mail.setCcAddresses(ccAddress.split(';'));
        if (!String.isBlank(bccAddress))
            mail.setBccAddresses(bccAddress.split(';'));
        if (orgWideEmailId != null)
            mail.setOrgWideEmailAddressId(orgWideEmailId);
        if (!attachments.isEmpty())
            mail.setFileAttachments(attachments);

        mail.setSaveAsActivity(false);
        Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ mail });

        /* ---------- LOG TASK ON CASE ---------- */
        String logBody = 'Email sent to: ' + toAddress + '\nSubject: ' + subject;
        if (!largeFilePairs.isEmpty()) {
            logBody += '\n\nLarge File Download Links:';
            for (String[] pair : largeFilePairs) {
                logBody += '\n' + pair[0] + ': ' + pair[1];
            }
        }
        Task t         = new Task();
        t.WhatId       = caseId;
        t.Subject      = 'Email Sent: ' + subject;
        t.Description  = logBody;
        t.Status       = 'Completed';
        t.ActivityDate = Date.today();
        t.Type         = 'Email';
        insert t;
    }
}