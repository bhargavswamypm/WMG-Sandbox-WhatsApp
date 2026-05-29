public with sharing class CaseMergeWrapper {

    @AuraEnabled public Id       AccountId;
    @AuraEnabled public String   AccountName;   // ✅ NEW — Account Name from lookup
    @AuraEnabled public Id       AssetId;
    @AuraEnabled public Id       BusinessHoursId;
    @AuraEnabled public String   Origin;
    @AuraEnabled public Id       OwnerId;
    @AuraEnabled public String   Reason;
    @AuraEnabled public Id       SourceId;
    @AuraEnabled public Boolean  IsClosedOnCreate;
    @AuraEnabled public String   ContactEmail;
    @AuraEnabled public String   ContactFax;
    @AuraEnabled public String   ContactMobile;
    @AuraEnabled public Id       ContactId;
    @AuraEnabled public String   ContactPhone;
    @AuraEnabled public Id       CreatedById;
    @AuraEnabled public Datetime ClosedDate;
    @AuraEnabled public Datetime CreatedDate;
    @AuraEnabled public String   Description;
    @AuraEnabled public Boolean  IsEscalated;
    @AuraEnabled public String   Comments;
    @AuraEnabled public Id       LastModifiedById;
    @AuraEnabled public Id       ParentId;
    @AuraEnabled public String   Priority;
    @AuraEnabled public String   Type;
    @AuraEnabled public String   SuppliedCompany;
    @AuraEnabled public String   SuppliedEmail;
    @AuraEnabled public String   SuppliedName;
    @AuraEnabled public String   SuppliedPhone;

    public CaseMergeWrapper(Case c) {
        this.AccountId        = c.AccountId;
        this.AccountName      = c.Account != null ? c.Account.Name : null; // ✅ from relationship
        this.AssetId          = c.AssetId;
        this.BusinessHoursId  = c.BusinessHoursId;
        this.Origin           = c.Origin;
        this.OwnerId          = c.OwnerId;
        this.Reason           = c.Reason;
        this.SourceId         = c.SourceId;
        this.IsClosedOnCreate = c.IsClosedOnCreate;
        this.ContactEmail     = c.ContactEmail;
        this.ContactFax       = c.ContactFax;
        this.ContactMobile    = c.ContactMobile;
        this.ContactId        = c.ContactId;
        this.ContactPhone     = c.ContactPhone;
        this.CreatedById      = c.CreatedById;
        this.ClosedDate       = c.ClosedDate;
        this.CreatedDate      = c.CreatedDate;
        this.Description      = c.Description;
        this.IsEscalated      = c.IsEscalated;
        this.Comments         = c.Comments;
        this.LastModifiedById = c.LastModifiedById;
        this.ParentId         = c.ParentId;
        this.Priority         = c.Priority;
        this.Type             = c.Type;
        this.SuppliedCompany  = c.SuppliedCompany;
        this.SuppliedEmail    = c.SuppliedEmail;
        this.SuppliedName     = c.SuppliedName;
        this.SuppliedPhone    = c.SuppliedPhone;
    }

    @AuraEnabled(cacheable=true)
    public static CaseMergeWrapper getCaseData(Id caseId) {
        Case c = [
            SELECT
                AccountId,
                Account.Name,          // ✅ query Account Name via relationship
                AssetId,
                BusinessHoursId,
                Origin,
                OwnerId,
                Reason,
                SourceId,
                IsClosedOnCreate,
                ContactEmail,
                ContactFax,
                ContactMobile,
                ContactId,
                ContactPhone,
                CreatedById,
                ClosedDate,
                CreatedDate,
                Description,
                IsEscalated,
                Comments,
                LastModifiedById,
                ParentId,
                Priority,
                Type,
                SuppliedCompany,
                SuppliedEmail,
                SuppliedName,
                SuppliedPhone
            FROM Case
            WHERE Id = :caseId
        ];
        return new CaseMergeWrapper(c);
    }
}