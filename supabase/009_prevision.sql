-- Previsión de tesorería: ingresos y gastos que se esperan, para ver el saldo de los próximos meses.
-- Las facturas emitidas sin cobrar y lo que falta por cobrar de las subvenciones concedidas entran solas;
-- aquí se guardan las previsiones que apunta el tesorero (de una vez o repetidas).

create table public.previsiones (
  id uuid primary key default gen_random_uuid(),
  tipo text not null check (tipo in ('ingreso', 'gasto')),
  concepto text not null check (length(trim(concepto)) > 0),
  categoria_id uuid references public.categorias(id),
  importe numeric(12,2) not null check (importe > 0),
  fecha date not null,                              -- próxima vez que se espera (avanza al cumplirse)
  repeticion text not null default 'no' check (repeticion in ('no', 'mensual', 'trimestral', 'anual')),
  hasta date,                                       -- última fecha de una previsión repetida (vacío: sin fin)
  notas text,
  estado text not null default 'activa' check (estado in ('activa', 'cumplida', 'quitada')),
  creado_por uuid references public.perfiles(id) default auth.uid(),
  creado_en timestamptz not null default now(),
  actualizado_en timestamptz not null default now(),
  check (hasta is null or hasta >= fecha or estado <> 'activa')
);
create index on public.previsiones (estado, fecha);
create index on public.previsiones (categoria_id);
create index on public.previsiones (creado_por);

alter table public.previsiones enable row level security;
revoke all on public.previsiones from anon;
create policy "ver" on public.previsiones for select to authenticated using ((select privado.es_miembro()));
create policy "crear" on public.previsiones for insert to authenticated with check ((select privado.puede_editar()));
create policy "editar" on public.previsiones for update to authenticated using ((select privado.puede_editar())) with check ((select privado.puede_editar()));
create trigger historial after insert or update or delete on public.previsiones for each row execute function privado.registrar_historial();

-- Fecha en que se espera cobrar lo que falta de una subvención concedida
alter table public.subvenciones add column cobro_previsto date;

create or replace function public.borrar_datos_prueba(p_empezar boolean default false) returns text[]
language plpgsql security definer set search_path = '' as $$
declare v_rutas text[];
begin
  if privado.mi_rol() is distinct from 'admin' then
    raise exception 'Solo el administrador puede borrar los datos de prueba.' using errcode = 'insufficient_privilege';
  end if;
  if not (select modo_pruebas from public.ajustes where id = 1) then
    raise exception 'La contabilidad ya está en uso real: no se pueden borrar datos.' using errcode = 'check_violation';
  end if;
  select coalesce(array_agg(x), '{}') into v_rutas from (
    select ruta as x from public.justificantes
    union all select ruta from public.subvencion_documentos
    union all select firma_persona from public.recibos where firma_persona is not null
    union all select firma_coral from public.recibos where firma_coral is not null) t;
  delete from public.subvencion_gastos where true;
  delete from public.subvencion_documentos where true;
  delete from public.recibos where true;
  delete from public.documentos where tipo <> 'presupuesto';
  delete from public.documentos where true;
  delete from public.clientes where true;
  delete from public.justificantes where true;
  delete from public.conciliaciones where true;
  delete from public.movimientos where true;
  delete from public.subvenciones where true;
  delete from public.memorias where true;
  delete from public.presupuesto_lineas where true;
  delete from public.previsiones where true;
  delete from public.historial where true;
  if p_empezar then
    update public.ajustes set modo_pruebas = false, en_uso_desde = current_date where id = 1;
  end if;
  return v_rutas;
end $$;
